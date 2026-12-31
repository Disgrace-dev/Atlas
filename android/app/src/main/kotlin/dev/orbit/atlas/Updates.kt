package dev.orbit.atlas

import android.app.*
import android.content.*
import android.content.pm.*
import android.net.Uri
import android.os.*
import android.provider.Settings
import io.flutter.plugin.common.MethodCall
import java.io.File
import java.util.concurrent.Executors

object Updates {
    private const val ID = 5032
    private val worker = Executors.newSingleThreadExecutor()
    private data class Asset(val version:String,val bytes:Long,val sha:String)
    @Volatile private var asset:Asset?=null
    @Volatile private var phase="idle"
    @Volatile private var received=0L
    @Volatile private var error=""
    @Volatile private var discard=-1L
    @Volatile private var token=0L
    private fun prefs(c:Context)=c.getSharedPreferences("atlas.installer",0)
    private fun folder(c:Context)=File(c.cacheDir,"updates").apply{mkdirs()}
    private fun apk(c:Context)=File(folder(c),"release.apk")
    private fun permitted(c:Context)=Build.VERSION.SDK_INT<26 || c.packageManager.canRequestPackageInstalls()

    @Synchronized private fun state(next:String,reason:String=""){
        error=reason
        phase=next
    }

    @Suppress("DEPRECATION")
    private fun validate(c:Context,f:File,r:Asset){
        val pm=c.packageManager
        val flags=if(Build.VERSION.SDK_INT>=28)PackageManager.GET_SIGNING_CERTIFICATES else PackageManager.GET_SIGNATURES
        val current=pm.getPackageInfo(c.packageName,flags)
        val candidate=pm.getPackageArchiveInfo(f.absolutePath,flags)?:throw SecurityException("invalid APK")
        fun signers(p:PackageInfo)=if(Build.VERSION.SDK_INT>=28)p.signingInfo?.apkContentsSigners?.toSet().orEmpty() else p.signatures?.toSet().orEmpty()
        fun code(p:PackageInfo)=if(Build.VERSION.SDK_INT>=28)p.longVersionCode else p.versionCode.toLong()
        if(c.packageName!="dev.orbit.atlas"||candidate.packageName!=c.packageName||candidate.versionName!=r.version||
            code(candidate)<=code(current)||signers(current).isEmpty()||signers(candidate)!=signers(current))throw SecurityException("identity")
    }

    @Synchronized fun background(c:Context,r:Map<String,Any>):String{
        val candidate=Asset(r["version"] as String,(r["bytes"] as Number).toLong(),r["sha"] as String)
        if(phase in listOf("permission","staging","installing"))return "busy"
        if(phase=="loading"||phase=="checking")return if(asset==candidate)phase else "busy"
        if(phase=="ready" && asset==candidate && apk(c).exists())return phase
        asset=candidate
        prepare(c,candidate,apk(c).length()==candidate.bytes)
        return phase
    }
    @Synchronized fun status()=phase
    @Synchronized fun pauseTransfer(){if(phase=="loading"){token++;state("idle")}}
    @Synchronized fun handle(a:Activity,m:MethodCall):Map<String,Any>{
        val c=a.applicationContext
        val release=Asset(m.argument<String>("version")!!,m.argument<Number>("bytes")!!.toLong(),m.argument<String>("sha")!!)
        require(release.sha.matches(Regex("[a-f0-9]{64}"))&&release.bytes in 1..ReleaseDownload.LIMIT)
        ReleaseDownload.release(release.version)
        if(asset!=release){
            if(phase=="installing"||phase=="staging")return mapOf("state" to "busy")
            token++
            asset=release
            received=0
            state("idle")
        }
        val file=apk(c)
        when(m.argument<String>("op")){
            "probe"->if(phase=="ready"&&!file.isFile)state("idle") else if(phase=="idle"&&file.isFile&&file.length()==release.bytes)prepare(c,release,true)
            "download"->if(phase in listOf("idle","failed"))prepare(c,release,false)
            "cancel"->{DownloadJob.cancel(c)
                if(phase=="loading"||phase=="checking"){
                discard=token
                token++
                received=0
                state("idle")
            }
            }
            "install"->if(phase=="ready"){
                if(!file.isFile)state("failed","Файл удалён системой. Скачайте его снова.")
                else if(!permitted(a)){
                    state("permission")
                    try{
                        a.startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,Uri.parse("package:"+c.packageName)))
                    }catch(_:Exception){state("ready","Разрешите установку из Атласа в настройках Android.")}
                }else install(c,release)
            }
            "resume"->if(phase=="permission"){
                if(permitted(a))install(c,release)
                else state("ready","Чтобы продолжить, разрешите установку из Атласа в настройках Android.")
            }
        }
        return mapOf("state" to phase,"received" to received,"error" to error)
    }

    private fun prepare(c:Context,r:Asset,cached:Boolean){
        val request=++token
        received=if(cached)r.bytes else 0
        state(if(cached)"checking" else "loading")
        worker.execute{
            val target=apk(c)
            val temp=File(folder(c),"download.part")
            try{
                if(request!=token)return@execute
                val partial=c.getSharedPreferences("partialUpdate",0)
                if(partial.getString("hash",null)!=r.sha){
                    temp.delete()
                    partial.edit().putString("hash",r.sha).commit()
                }
                if(cached){
                    target.inputStream().use{ReleaseDownload.verify(it,null,r.bytes,r.sha){request==token}}
                }else{
                    target.delete()
                    if(folder(c).usableSpace<r.bytes-temp.length()+16*1024*1024)throw java.io.IOException("storage")
                    ReleaseDownload.fetch(r.version,temp,r.bytes,r.sha){n->
                        if(request==token)received=n
                        request==token
                    }
                    synchronized(this){
                        if(request!=token)return@execute
                        state("checking")
                    }
                }
                validate(c,if(cached)target else temp,r)
                synchronized(this){
                    if(request!=token)return@execute
                    if(!cached)check(temp.renameTo(target))
                    state("ready")
                }
            }catch(e:Exception){
                synchronized(this){
                    if(request==token){
                        target.delete()
                        if(e is SecurityException)temp.delete()
                        state("failed",when{
                            e is SecurityException->"Не совпала версия, подпись или контрольная сумма APK. Установка заблокирована."
                            e.message=="storage"->"Недостаточно места. Освободите память и повторите."
                            else->"Загрузка прервалась. Проверьте подключение и повторите."
                        })
                    }
                }
            }finally{if(request!=token && discard==request)temp.delete()}
        }
    }

    private fun install(c:Context,r:Asset){
        state("staging")
        worker.execute{
            val installer=c.packageManager.packageInstaller
            var id=-1
            try{
                val file=apk(c)
                validate(c,file,r)
                val params=PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
                params.setAppPackageName(c.packageName)
                params.setSize(r.bytes)
                if(Build.VERSION.SDK_INT>=31)params.setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_REQUIRED)
                id=installer.createSession(params)
                installer.openSession(id).use{session->
                    session.openWrite("base.apk",0,r.bytes).use{out->
                        file.inputStream().use{ReleaseDownload.verify(it,out,r.bytes,r.sha){true}}
                        session.fsync(out)
                    }
                    val callback=Intent(c,InstallResult::class.java).setAction("dev.orbit.atlas.INSTALL_RESULT")
                    val flags=PendingIntent.FLAG_UPDATE_CURRENT or (if(Build.VERSION.SDK_INT>=31)PendingIntent.FLAG_MUTABLE else 0)
                    val status=PendingIntent.getBroadcast(c,id,callback,flags)
                    check(prefs(c).edit().putString("version",r.version).putInt("session",id).putLong("started",System.currentTimeMillis()).commit())
                    state("installing")
                    session.commit(status.intentSender)
                }
            }catch(e:Exception){
                if(id>=0)runCatching{installer.abandonSession(id)}
                prefs(c).edit().clear().apply()
                if(e is SecurityException||!apk(c).exists()){
                    apk(c).delete()
                    state("failed","Не удалось проверить APK. Загрузите обновление заново.")
                }else state("ready","Не удалось начать установку. Проверьте свободное место и разрешения.")
            }
        }
    }

    fun result(c:Context,i:Intent){
        val store=prefs(c)
        val id=store.getInt("session",-1)
        if(id<0||i.getIntExtra(PackageInstaller.EXTRA_SESSION_ID,-2)!=id)return
        when(i.getIntExtra(PackageInstaller.EXTRA_STATUS,PackageInstaller.STATUS_FAILURE)){
            PackageInstaller.STATUS_PENDING_USER_ACTION->{
                @Suppress("DEPRECATION")
                val confirm=i.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)
                try{
                    c.startActivity(requireNotNull(confirm).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                }catch(_:Exception){
                    runCatching{c.packageManager.packageInstaller.abandonSession(id)}
                    store.edit().clear().apply()
                    state("ready","Android не открыл окно установки. Повторите попытку.")
                }
            }
            PackageInstaller.STATUS_SUCCESS->replaced(c)
            else->{
                store.edit().clear().apply()
                val reason=when(i.getIntExtra(PackageInstaller.EXTRA_STATUS,-1)){
                    PackageInstaller.STATUS_FAILURE_ABORTED->"Установка отменена. APK сохранён."
                    PackageInstaller.STATUS_FAILURE_STORAGE->"Недостаточно места для установки."
                    PackageInstaller.STATUS_FAILURE_BLOCKED->"Android заблокировал установку. Проверьте разрешения."
                    else->"Android не установил обновление. Текущая версия не изменилась."
                }
                state("ready",reason)
            }
        }
    }

    fun replaced(c:Context){
        val p=prefs(c)
        val version=p.getString("version",null)?:return
        if(c.packageManager.getPackageInfo(c.packageName,0).versionName!=version)return
        val elapsed=System.currentTimeMillis()-p.getLong("started",0)
        p.edit().clear().commit()
        apk(c).delete()
        if(elapsed !in 0..1800000L)return
        val launch=Intent(c,MainActivity::class.java).setAction(Intent.ACTION_MAIN)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        runCatching{
            val nm=c.getSystemService(NotificationManager::class.java)
            val channel="atlas.updated"
            val builder=if(Build.VERSION.SDK_INT>=26){
                nm.createNotificationChannel(NotificationChannel(channel,"Обновления",NotificationManager.IMPORTANCE_LOW))
                Notification.Builder(c,channel)
            }else Notification.Builder(c)
            val open=PendingIntent.getActivity(c,ID,launch,PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            nm.notify(ID,builder.setSmallIcon(R.drawable.tile_atlas).setAutoCancel(true)
                .setContentTitle("Атлас обновлён до $version").setContentText("Нажмите, чтобы открыть").setContentIntent(open).build())
        }
        runCatching{c.startActivity(launch)}
    }
    fun opened(c:Context){c.getSystemService(NotificationManager::class.java).cancel(ID)}
}

class InstallResult:BroadcastReceiver(){
    override fun onReceive(c:Context,i:Intent){Updates.result(c,i)}
}
class Updated:BroadcastReceiver(){
    override fun onReceive(c:Context,i:Intent){
        if(i.action==Intent.ACTION_MY_PACKAGE_REPLACED)Updates.replaced(c)
    }
}
