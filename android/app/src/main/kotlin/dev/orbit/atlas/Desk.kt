package dev.orbit.atlas

import android.app.*
import android.app.job.*
import android.content.*
import android.os.*
import android.security.keystore.*
import android.util.Base64
import org.json.*
import java.net.*
import java.security.KeyStore
import java.util.*
import javax.crypto.*
import javax.crypto.spec.GCMParameterSpec
import java.util.concurrent.Executors

// All mutations (including RemoteInput and reboot) run on the same queue.
object Desk {
    val queue = Executors.newSingleThreadExecutor()
    const val CHECK = 807
    const val SEND = 808
    const val CHANNEL = "atlas.quiet.v1"
    private const val alias = "atlas.desk.v1"
    private fun cipherKey(): SecretKey {
        val ks=KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (ks.getKey(alias,null) as? SecretKey)?.let { return it }
        return KeyGenerator.getInstance("AES","AndroidKeyStore").run {
            init(KeyGenParameterSpec.Builder(alias,KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build())
            generateKey()
        }
    }
    fun load(c: Context): JSONObject {
        val stored=c.getSharedPreferences(alias,0).getString("box",null) ?: return JSONObject()
        val bytes=Base64.decode(stored,Base64.NO_WRAP)
        val cipher=Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE,cipherKey(),GCMParameterSpec(128,bytes,0,12))
        return JSONObject(String(cipher.doFinal(bytes,12,bytes.size-12),Charsets.UTF_8))
    }
    fun save(c: Context,s: JSONObject) {
        val cipher=Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE,cipherKey())
        val bytes=cipher.iv+cipher.doFinal(s.toString().toByteArray())
        check(c.getSharedPreferences(alias,0).edit().putString("box",Base64.encodeToString(bytes,Base64.NO_WRAP)).commit())
    }
    fun rows(s: JSONObject): JSONArray = s.optJSONArray("rows") ?: JSONArray().also{s.put("rows",it)}
    fun items(s:JSONObject)=rows(s).let { a -> List(a.length()){a.getJSONObject(it)} }
    private fun jobs(c: Context)=c.getSystemService(JobScheduler::class.java)
    fun schedule(c:Context,s:JSONObject){
        val scheduler=jobs(c)
        val alarm=c.getSystemService(AlarmManager::class.java)
        val wake=PendingIntent.getBroadcast(c,0,Intent(c,DeskReceiver::class.java).setAction("due"),PendingIntent.FLAG_IMMUTABLE)
        alarm.cancel(wake)
        if(!s.optBoolean("active")){
            scheduler.cancel(CHECK)
            scheduler.cancel(SEND)
            return
        }
        if(scheduler.getPendingJob(CHECK)==null) scheduler.schedule(JobInfo.Builder(CHECK,ComponentName(c,DeskJob::class.java))
            .setPeriodic(15*60000L).build())
        if(!enabled(c))return
        val next=(items(s).filter{!it.optBoolean("done")}.map{it.optLong("due")}+listOfNotNull(Routines.next(s))).filter{it>0}.minOrNull()
        if(next!=null)alarm.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,maxOf(next,System.currentTimeMillis()+2000),wake)
    }
    private fun number(id:String)=10000+(id.hashCode() and 0x3fffffff)
    private fun action(c:Context,id:String,kind:String,title:String):Notification.Action {
        val intent=Intent(c,DeskReceiver::class.java).setAction(kind).putExtra("id",id)
        val flags=if(kind!="reply") PendingIntent.FLAG_IMMUTABLE else if(Build.VERSION.SDK_INT>=31) PendingIntent.FLAG_MUTABLE else 0
        val pi=PendingIntent.getBroadcast(c,number(id),intent,PendingIntent.FLAG_UPDATE_CURRENT or flags)
        val b=Notification.Action.Builder(null as android.graphics.drawable.Icon?,title,pi)
        if(kind=="reply") b.addRemoteInput(RemoteInput.Builder("text").setLabel("Ответить Атласу").build())
        if(Build.VERSION.SDK_INT>=31)b.setAuthenticationRequired(true)
        return b.build()
    }
    fun enabled(c:Context):Boolean {
        val mgr=c.getSystemService(NotificationManager::class.java)
        return mgr.areNotificationsEnabled() && (Build.VERSION.SDK_INT<26 || mgr.getNotificationChannel(CHANNEL)?.importance!=NotificationManager.IMPORTANCE_NONE)
    }
    @Suppress("DEPRECATION")
    fun show(c:Context,t:JSONObject){
        if(!enabled(c))return
        val nm=c.getSystemService(NotificationManager::class.java)
        val id=t.getString("id")
        val b=if(Build.VERSION.SDK_INT>=26){
            nm.createNotificationChannel(NotificationChannel(CHANNEL,"Тихие сообщения Атласа",NotificationManager.IMPORTANCE_LOW).apply{
                setSound(null,null);enableVibration(false);setShowBadge(false)
            })
            Notification.Builder(c,CHANNEL)
        }else Notification.Builder(c).setPriority(Notification.PRIORITY_LOW).setDefaults(0)
        val style=Notification.MessagingStyle("Вы")
        val a=t.getJSONArray("messages")
        for(i in 0 until a.length()){
            val m=a.getJSONObject(i)
            val who:CharSequence?=if(m.getString("role")=="user")null else "Атлас"
            val content=m.getString("content")
            style.addMessage(if(who==null)content else NotificationDates.format(content,System.currentTimeMillis()),m.getLong("time"),who)
        }
        b.setStyle(style).setSmallIcon(android.R.drawable.ic_dialog_email).setOnlyAlertOnce(true)
            .setVisibility(Notification.VISIBILITY_PRIVATE).setCategory(Notification.CATEGORY_MESSAGE)
            .setDeleteIntent(PendingIntent.getBroadcast(c,number(id),Intent(c,DeskReceiver::class.java).setAction("dismiss").putExtra("id",id),PendingIntent.FLAG_IMMUTABLE))
        val shortcut=when(t.optInt("shortcut")){
            11->c.packageManager.getLaunchIntentForPackage("com.spotify.music")?:Intent(Intent.ACTION_VIEW,android.net.Uri.parse("https://open.spotify.com/"))
            12->Intent(android.provider.Settings.ACTION_WIFI_SETTINGS)
            else->null
        }
        if(shortcut!=null)b.addAction(Notification.Action.Builder(null as android.graphics.drawable.Icon?,"Открыть",PendingIntent.getActivity(c,number(id),shortcut,PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)).build())
        if(!t.has("pending"))b.addAction(action(c,id,"reply","Ответить"))
        if(t.has("row") && !t.optBoolean("closed")){
            b.addAction(action(c,id,"done","Готово"))
            b.addAction(action(c,id,"later","+15 минут"))
        }
        nm.notify(number(id),b.build())

    }
    fun add(t:JSONObject,role:String,text:String){
        val a=t.getJSONArray("messages")
        a.put(JSONObject().put("role",role).put("content",text.take(1000)).put("time",System.currentTimeMillis()))
        while(a.length()>10)a.remove(0)
    }
    fun threads(s:JSONObject):JSONObject=s.optJSONObject("threads")?:JSONObject().also{s.put("threads",it)}
    fun send(c:Context,s:JSONObject,text:String,row:JSONObject?=null,shortcut:Int=0){
        val id=UUID.randomUUID().toString()
        val t=JSONObject().put("id",id).put("messages",JSONArray())
        if(shortcut!=0)t.put("shortcut",shortcut)
        if(row!=null)t.put("row",row.getString("id"))
        add(t,"assistant",text)
        val threads=threads(s)
        if(threads.length()>=25){
            val old=threads.keys().asSequence().firstOrNull{!threads.getJSONObject(it).has("pending")}?:return
            threads.remove(old)
            c.getSystemService(NotificationManager::class.java).cancel(number(old))
        }
        threads.put(id,t)
        save(c,s)
        show(c,t)
    }
    fun forgetRow(c:Context,s:JSONObject,row:String){
        val table=threads(s)
        val ids=table.keys().asSequence().filter{table.getJSONObject(it).optString("row")==row}.toList()
        for(id in ids){
            table.remove(id)
            c.getSystemService(NotificationManager::class.java).cancel(number(id))
        }
    }
    fun clear(c:Context,s:JSONObject){
        threads(s).keys().forEach{c.getSystemService(NotificationManager::class.java).cancel(number(it))}
        s.remove("threads")
        jobs(c).cancel(SEND)
    }
    fun budget(s:JSONObject):Boolean{
        val today=java.text.SimpleDateFormat("yyyyMMdd",java.util.Locale.US).format(java.util.Date())
        if(s.optString("countDay")!=today)s.put("countDay",today).put("countPing",0)
        return s.optInt("countPing")<s.optInt("dailyLimit",3).coerceIn(1,8)
    }
    fun count(s:JSONObject){s.put("countPing",s.optInt("countPing")+1)}
    fun tick(c:Context,s:JSONObject){
        if(!s.optBoolean("active")||!enabled(c))return
        val now=System.currentTimeMillis()
        val cal=Calendar.getInstance()
        val hour=cal.get(Calendar.HOUR_OF_DAY)
        val day=cal.get(Calendar.YEAR)*1000+cal.get(Calendar.DAY_OF_YEAR)
        val open=items(s).filter{!it.optBoolean("done")}.sortedByDescending{it.optInt("priority",1)}
        val due=open.filter{it.optLong("due") in 1..now}
        for(r in due){
            if(r.has("job")){
                try{
                    val message=Ambient.check(c,s,r)
                    r.put("done",true).put("due",0)
                    if(message!=null){send(c,s,message,r);Windows.job(c)}
                }catch(_:Exception){
                    if(!r.optBoolean("retried"))r.put("retried",true).put("due",now+600000L)
                    else{r.put("done",true).put("due",0);send(c,s,"Не удалось проверить прогноз после повторной попытки.",r)}
                }
                continue
            }
            val daily=r.optBoolean("daily")
            if(daily){
                r.put("due",Agenda.next(r.getLong("due"),now,r.optInt("repeatIndex",1),r.optInt("anchor",1)))
            }else r.put("due",0).put("done",true)
            send(c,s,"Напоминаю: "+r.getString("text")+". Получилось сделать?",r)
        }
        schedule(c,s)
        val power=c.getSystemService(BatteryManager::class.java)
        Routines.tick(c,s,day,hour*60+cal.get(Calendar.MINUTE),power.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY),power.isCharging)
        val start=s.optInt("from",9)
        val end=s.optInt("until",21)
        if(!s.optBoolean("proactive",true)||!budget(s))return
        if(due.isNotEmpty()){s.put("last",now);save(c,s);return}
        if(!PromptPolicy.canAsk(hour,start,end,now,s.optLong("last"),s.optInt("gap",4)))return
        val battery=c.getSystemService(BatteryManager::class.java)
        val charge=battery.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
        val task=open.firstOrNull{it.getString("kind") in listOf("Задача","Покупка","Привычка") && it.optInt("asked")!=day && it.optLong("due")==0L}
        val event=if(s.optBoolean("agenda")) Devices.nextEvent(c,now) else null
        val name=s.optString("name").takeIf{it.isNotBlank()}?.let{it+", "} ?: ""
        val todo=open.filter{it.optString("kind") in listOf("Покупка","Привычка","Задача")}
        val stale=todo.firstOrNull{it.optString("kind")=="Задача" && it.optLong("created",now)<now-7*86400000L && !it.optBoolean("reviewed")}
        val tomorrow=Calendar.getInstance().apply{add(Calendar.DAY_OF_YEAR,1);set(Calendar.HOUR_OF_DAY,5);set(Calendar.MINUTE,0)}
        val early=if(s.optBoolean("earlyAlarm")&&hour==end-1&&s.optInt("earlyDay")!=day) (0..3).firstNotNullOfOrNull{Devices.nextEvent(c,tomorrow.timeInMillis+it*3600000L)} else null
        val rain=s.optString("rainCity")
        if(s.optBoolean("rainAlerts")&&rain.isNotBlank()&&s.optInt("rainDay")!=day){
            s.put("rainDay",day)
            save(c,s)
            network.execute{
                val report=runCatching{Ambient.check(c,s,JSONObject().put("job","rain").put("city",rain))}.getOrNull()
                queue.execute{
                    val latest=load(c)
                    val time=System.currentTimeMillis()
                    if(report!=null&&latest.optBoolean("active")&&latest.optBoolean("rainAlerts")&&latest.optBoolean("proactive",true)&&latest.optString("rainCity")==rain&&budget(latest)&&PromptPolicy.canAsk(Calendar.getInstance().get(Calendar.HOUR_OF_DAY),latest.optInt("from",9),latest.optInt("until",21),time,latest.optLong("last"),latest.optInt("gap",4))){
                        count(latest);latest.put("last",time)
                        send(c,latest,"$report. Возможны осадки. Напомнить про зонт через 15 минут?")
                    }
                }
            }
            return
        }
        val summaryKey=if(hour==start)"morning" else "evening"
        when{
            early!=null->{s.put("earlyDay",day);send(c,s,"Завтра рано утром $early. Проверьте будильник перед сном.")}
            s.optBoolean("focusTasks")&&stale!=null->{stale.put("reviewed",true);send(c,s,"Уже неделю открыта задача «"+stale.optString("text")+"». Хотите разбить её на короткие шаги?")}
            s.optBoolean("weekly") && cal.get(Calendar.DAY_OF_WEEK)==Calendar.SUNDAY && hour>=end-3 && s.optInt("week")!=day->{
                s.put("week",day)
                val completed=items(s).count{it.optString("kind")=="Задача" && it.optBoolean("done") && it.optLong("completed")>now-604800000L}
                val pending=open.count{it.optString("kind")=="Задача"}
                send(c,s,"Итоги за 7 дней. Задач выполнено: $completed. Осталось: $pending.")
            }
            s.has("topic") && now>=s.optLong("when") && s.optBoolean("follow")->{
                val topic=s.remove("topic")?.toString() ?: return
                if(now-s.optLong("when")>86400000L){save(c,s);return}
                val verb=when(topic){"экзамен"->"прошёл";"встреча","тренировка","презентация","поездка"->"прошла";else->"прошло"}
                send(c,s,name+"как "+verb+" "+topic+"?")
            }
            s.optBoolean("summary") && (hour==start || hour==end-1) && s.optInt(summaryKey)!=day && todo.isNotEmpty()->{
                s.put(summaryKey,day)
                val greeting=if(hour==start)"Доброе утро! С чего начнём?" else "Как прошёл день? Остались дела."
                send(c,s,greeting+" "+todo.take(3).joinToString(" · "){it.getString("text").take(70)})
            }
            event!=null && s.optString("event")!=event -> {
                s.put("event",event)
                send(c,s,name+"скоро "+event+". Напомнить ещё раз через 15 минут?")
            }
            s.optBoolean("batteryPing",true) && charge in 1..15 && !battery.isCharging && s.optInt("low")!=day -> {
                s.put("low",day)
                send(c,s,"Осталось "+charge+"% заряда. Напомнить про зарядку через 15 минут?")
            }
            stale!=null && s.optBoolean("taskPing",true) -> {
                stale.put("reviewed",true)
                send(c,s,"Задача «"+stale.optString("text")+"» открыта больше недели. Она ещё актуальна?",stale)
            }
            task!=null && s.optBoolean("taskPing",true) -> {
                task.put("asked",day)
                val label=when(task.getString("kind")){"Покупка"->"уже удалось купить";"Привычка"->"сегодня получилось";else->"как продвигается задача"}
                send(c,s,name+label+" «"+task.getString("text")+"»?",task)
            }
            else -> return
        }
        count(s)
        s.put("last",now)
        save(c,s)
    }
    fun create(s:JSONObject,kind:String,text:String,due:Long=0,daily:Boolean=false):JSONObject{
        require(text.isNotBlank() && rows(s).length()<300)
        val r=JSONObject().put("created",System.currentTimeMillis()).put("id",UUID.randomUUID().toString()).put("kind",kind).put("text",text.take(500)).put("due",due).put("daily",daily)
        rows(s).put(r)
        return r
    }
    fun receive(c:Context,intent:Intent){
        val s=load(c)
        if(intent.action=="audioChange"){
            if(s.has("rules"))tick(c,s)
            return
        }
        if(intent.action==Intent.ACTION_BOOT_COMPLETED||intent.action=="due"){schedule(c,s);tick(c,s);return}
        if(!s.optBoolean("active"))return
        val id=intent.getStringExtra("id")?:return
        val t=threads(s).optJSONObject(id)?:return
        if(intent.action=="dismiss"){threads(s).remove(id);save(c,s);return}
        if(c.getSystemService(KeyguardManager::class.java).isDeviceLocked)return
        val input=when(intent.action){
            "done"->"Готово"
            "later"->"Через 15 минут"
            "reply"->RemoteInput.getResultsFromIntent(intent)?.getCharSequence("text")?.toString()?.trim()?.take(600)?:return
            else->return
        }
        if(input.isEmpty()||t.has("pending"))return
        val q=input.lowercase().trimEnd('.','!')
        val first=t.getJSONArray("messages").getJSONObject(0).getString("content")
        val item=items(s).find{it.getString("id")==t.optString("row")}
        val match=PromptPolicy.delay(q)
        val yes=q in listOf("да","давай","ага","конечно") && t.getJSONArray("messages").length()==1
        add(t,"user",input)
        val reply=when {
            q in listOf("стоп","не пиши","не пиши мне","отключи сообщения")->{
                s.put("proactive",false)
                "Отключил инициативные сообщения. Заданные напоминания остаются."
            }
            match!=null || (yes && first.endsWith("15 минут?")) -> {
                val delay=match?.first?:900000L
                val due=System.currentTimeMillis()+delay
                if(delay<1)"Укажите время больше нуля."
                else{
                    val text=match?.second.orEmpty().ifBlank{item?.getString("text")?:if(first.endsWith("про зонт через 15 минут?"))"Возьмите зонт перед выходом" else first.substringBefore(". Напомнить")}
                    if(item!=null && !item.optBoolean("daily") && !t.optBoolean("closed") && match?.second.isNullOrBlank()){
                        item.put("due",due).put("done",false)
                    }else create(s,"Напоминание",text,due)
                    t.put("closed",true)
                    "Хорошо, напомню "+java.text.SimpleDateFormat("dd.MM в HH:mm",Locale.getDefault()).format(Date(due))+"."
                }
            }
            item!=null && !t.optBoolean("closed") && PromptPolicy.complete(q,first.endsWith("?")&&!first.contains("как продвигается")) ->{
                if(!item.optBoolean("daily") && item.optString("kind")!="Привычка")item.put("done",true).put("due",0).put("completed",System.currentTimeMillis()).put("checked",item.optJSONArray("parts")?:JSONArray())
                t.put("closed",true)
                "Отлично, отметил выполнение."
            }
            q in listOf("нет","не сейчас","позже","пока нет")->"Хорошо. Чтобы отложить, напишите, например, «через 20 минут»."
            s.optString("key").isEmpty()->"Могу отметить «Готово» или напомнить позже. Для свободного диалога включите ответы ИИ в разделе «Планы»."
            else->null
        }
        if(reply!=null)add(t,"assistant",reply) else t.put("pending",UUID.randomUUID().toString())
        save(c,s);schedule(c,s);show(c,t)
        if(reply==null){
            jobs(c).schedule(JobInfo.Builder(SEND,ComponentName(c,DeskJob::class.java))
                .setMinimumLatency(0).setOverrideDeadline(1000).build())
        }
    }
    // Never echo provider payloads or credentials on a notification.
    private class ReplyFailure(val code:Int):Exception()
    private fun failureText(error:Exception):String = when(error){
        is ReplyFailure -> when(val code=error.code){
            401 -> "OpenRouter отклонил API-ключ (401). Проверьте ключ в настройках Атласа."
            402 -> "OpenRouter не разрешил расход (402). Проверьте баланс и бюджет ключа."
            403 -> "OpenRouter запретил запрос (403). Проверьте ограничения ключа и модели."
            404 -> "Модель или её провайдер недоступны в OpenRouter (404)."
            408,504 -> "OpenRouter не успел ответить ($code). Попробуйте позже."
            429 -> "Nemotron · Превышен лимит запросов OpenRouter (429). Попробуйте позже."
            500,502,503 -> "Сбой у OpenRouter или провайдера модели ($code). Попробуйте позже."
            0 -> "Модель не прислала текст. Попробуйте задать вопрос короче."
            else -> "Не удалось выполнить запрос к OpenRouter. Код $code."
        }
        is SocketTimeoutException -> "Время ожидания ответа OpenRouter истекло. Попробуйте позже."
        is UnknownHostException,is ConnectException,is NoRouteToHostException -> "Не удалось подключиться к OpenRouter. Проверьте интернет на телефоне."
        is javax.net.ssl.SSLException -> "Не удалось установить защищённое соединение с OpenRouter."
        is JSONException -> "OpenRouter прислал ответ в неожиданном формате."
        is java.io.IOException -> "Соединение с OpenRouter прервалось. Попробуйте ещё раз."
        else -> "Не удалось обработать ответ в уведомлении. Попробуйте через чат Атласа."
    }
    private fun day()=System.currentTimeMillis()/86400000
    fun usage(c:Context,id:String):String{
        if(!id.matches(Regex("[a-f0-9]{64}")))return "{}"
        val obj=JSONObject(c.getSharedPreferences("atlas.counts",0).getString(id,"{}")?:"{}")
        return if(obj.optLong("day")==day())obj.toString() else "{}"
    }
    private fun record(c:Context,key:String,u:JSONObject?,failed:Boolean){
        val id=java.security.MessageDigest.getInstance("SHA-256").digest(key.toByteArray()).joinToString(""){"%02x".format(it)}
        val obj=JSONObject(usage(c,id)).put("day",day())
        fun inc(name:String,count:Int){obj.put(name,obj.optInt(name)+count)}
        inc("requests",1);inc("errors",if(failed)1 else 0)
        inc("in",u?.optInt("prompt_tokens")?:0);inc("out",u?.optInt("completion_tokens")?:0)
        c.getSharedPreferences("atlas.counts",0).edit().putString(id,obj.toString()).apply()
    }
    private fun routed(c:Context,s:JSONObject,key:String,t:JSONObject):String{
        val keys=linkedSetOf(key)
        s.optJSONArray("reserves")?.let{a->for(i in 0 until a.length())keys.add(a.getString(i))}
        for(candidate in keys){
            var count:JSONObject?=null
            var failed=true
            try{
                val value=answer(candidate,t){count=it}
                failed=false
                return value
            }catch(e:ReplyFailure){
                if(candidate==keys.last()||e.code !in listOf(401,402,429))throw e
            }finally{runCatching{record(c,candidate,count,failed)}}
        }
        throw ReplyFailure(0)
    }
    private fun answer(key:String,t:JSONObject,report:(JSONObject?)->Unit):String{
        val messages=JSONArray().put(JSONObject().put("role","system").put("content",
            "Ты Атлас. Тихий диалог в уведомлении. Отвечай кратко на русском, 1–3 предложения. У тебя нет инструментов. Не утверждай, что изменил или отправил что-то. Можно подсказать ответы «Готово» или «через 15 минут»."))
        val a=t.getJSONArray("messages")
        for(i in 0 until a.length()){
            val m=a.getJSONObject(i)
            if(m.optBoolean("failed"))continue
            val role=m.getString("role")
            val content=m.getString("content").replace(key,"[скрыто]")
            // Start the conversation with a user turn even when Atlas initiated the notification.
            if(messages.length()==1 && role=="assistant"){
                messages.put(JSONObject().put("role","user").put("content","Предыдущее уведомление Атласа: «$content»"))
            }else{
                val last=messages.getJSONObject(messages.length()-1)
                if(last.optString("role")==role){
                    last.put("content",last.getString("content")+"\n"+content)
                }else messages.put(JSONObject().put("role",role).put("content",content))
            }
        }
        val url=URL("https://openrouter.ai/api/v1/chat/completions").openConnection() as HttpURLConnection
        try{
            url.instanceFollowRedirects=false
            url.connectTimeout=10000;url.readTimeout=45000
            url.requestMethod="POST";url.doOutput=true
            url.setRequestProperty("Authorization","Bearer "+key)
            url.setRequestProperty("Content-Type","application/json")
            val body=JSONObject().put("model","nvidia/nemotron-3.5-super-vl:free").put("messages",messages).put("max_tokens",3000)
            url.outputStream.use{it.write(body.toString().toByteArray())}
            val status=url.responseCode
            if(status !in 200..299){
                url.errorStream?.close()
                throw ReplyFailure(status)
            }
            val data=JSONObject(url.inputStream.bufferedReader(Charsets.UTF_8).use{it.readText()})
            report(data.optJSONObject("usage"))
            data.optJSONObject("error")?.let{throw ReplyFailure(it.optInt("code",502))}
            val choice=data.optJSONArray("choices")?.optJSONObject(0)?:throw ReplyFailure(0)
            choice.optJSONObject("error")?.let{throw ReplyFailure(it.optInt("code",502))}
            val content=choice.optJSONObject("message")?.opt("content") as? String
            if(content.isNullOrBlank())throw ReplyFailure(0)
            return content.trim().replace(key,"[скрыто]").take(900)
        }finally{url.disconnect()}
    }
    val network=Executors.newSingleThreadExecutor()
    fun drain(c:Context,finished:()->Unit){
        val s=load(c)
        val table=threads(s)
        val t=table.keys().asSequence().map{table.getJSONObject(it)}.firstOrNull{it.has("pending")}
        val key=s.optString("key")
        if(t==null||key.isBlank()||!s.optBoolean("active")){finished();return}
        network.execute{
            val result=try{routed(c,s,key,t) to false}catch(e:Exception){failureText(e) to true}
            queue.execute{
                try{
                    val fresh=load(c)
                    val current=threads(fresh).optJSONObject(t.getString("id"))
                    if(current!=null && current.optString("pending")==t.getString("pending") && fresh.optString("key")==key){
                        current.remove("pending");add(current,"assistant",result.first)
                        if(result.second){
                            val history=current.getJSONArray("messages")
                            history.getJSONObject(history.length()-1).put("failed",true)
                        }
                        save(c,fresh);show(c,current)
                    }
                    drain(c,finished)
                }catch(_:Exception){finished()}
            }
        }
    }
}

class DeskReceiver:BroadcastReceiver(){
    override fun onReceive(context:Context,intent:Intent){
        val ticket=goAsync()
        Desk.queue.execute{try{Desk.receive(context,intent)}catch(_:Exception){}finally{ticket.finish()}}
    }
}
class DeskJob:JobService(){
    override fun onStartJob(p:JobParameters):Boolean{
        val finish={Handler(Looper.getMainLooper()).post{jobFinished(p,false)};Unit}
        Desk.queue.execute{
            try{
                if(p.jobId==Desk.SEND)Desk.drain(this,finish)
                else{Desk.tick(this,Desk.load(this));Desk.drain(this,finish)}
            }catch(_:Exception){finish()}
        }
        return true
    }
    override fun onStopJob(p:JobParameters)=p.jobId==Desk.SEND
}
