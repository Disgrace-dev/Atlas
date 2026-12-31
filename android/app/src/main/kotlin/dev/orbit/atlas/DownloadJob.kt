package dev.orbit.atlas

import android.app.job.*
import android.content.*
import android.os.*
import android.net.*
import io.flutter.plugin.common.MethodCall

class DownloadJob:JobService(){
    companion object{
        const val JOB=5134
        fun cancel(c:Context){c.getSystemService(JobScheduler::class.java).cancel(JOB)}
        fun wifi(c:Context):Boolean{
            val m=c.getSystemService(ConnectivityManager::class.java)
            return m.getNetworkCapabilities(m.activeNetwork)?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)==true
        }
        fun schedule(c:Context,m:MethodCall):Boolean{
            if(m.argument<Boolean>("off")==true){cancel(c);return true}
            val version=m.argument<String>("version")!!
            val sha=m.argument<String>("sha")!!
            val size=m.argument<Number>("bytes")!!.toLong()
            val auto=m.argument<Boolean>("wifi")==true
            ReleaseDownload.release(version)
            require(size in 1..ReleaseDownload.LIMIT && sha.matches(Regex("[a-f0-9]{64}")))
            val options=PersistableBundle().apply{
                putString("version",version);putString("sha",sha);putLong("bytes",size);putBoolean("wifi",auto)
            }
            val job=JobInfo.Builder(JOB,ComponentName(c,DownloadJob::class.java))
                .setExtras(options).setRequiredNetworkType(if(auto) JobInfo.NETWORK_TYPE_UNMETERED else JobInfo.NETWORK_TYPE_ANY)
                .setBackoffCriteria(60000,JobInfo.BACKOFF_POLICY_EXPONENTIAL).build()
            return c.getSystemService(JobScheduler::class.java).schedule(job)==JobScheduler.RESULT_SUCCESS
        }
    }
    private val handler=Handler(Looper.getMainLooper())
    private var running=false
    override fun onStartJob(params:JobParameters):Boolean{
        val x=params.extras
        val version=x.getString("version")?:return false
        if(packageManager.getPackageInfo(packageName,0).versionName==version)return false
        if(x.getBoolean("wifi")&&!wifi(this)){handler.post{jobFinished(params,true)};return true}
        val state=Updates.background(this,mapOf("version" to version,"sha" to x.getString("sha")!!,"bytes" to x.getLong("bytes")))
        if(state!="loading"&&state!="checking")return false
        running=true
        handler.postDelayed(object:Runnable{
            override fun run(){
                if(!running)return
                val phase=Updates.status()
                if(phase=="loading"&&x.getBoolean("wifi")&&!wifi(this@DownloadJob)){
                    Updates.pauseTransfer();running=false;jobFinished(params,true);return
                }
                if(phase=="loading"||phase=="checking")handler.postDelayed(this,800)
                else{running=false;jobFinished(params,false)}
            }
        },800)
        return true
    }
    override fun onStopJob(params:JobParameters):Boolean{
        running=false
        handler.removeCallbacksAndMessages(null)
        Updates.pauseTransfer()
        return true
    }
}
