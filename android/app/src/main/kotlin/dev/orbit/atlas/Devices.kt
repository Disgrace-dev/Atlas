package dev.orbit.atlas

import android.app.*
import android.content.*
import android.net.Uri
import android.os.*
import android.provider.*
import android.media.AudioManager
import android.view.KeyEvent
import android.hardware.camera2.*
import android.location.*
import android.Manifest.permission.*
import io.flutter.plugin.common.MethodCall
import org.json.*
import java.util.*
import java.net.*
import java.text.SimpleDateFormat

object Devices {
    fun permissions(group:String):Array<String> = when(group){
        "pictures"->if(Build.VERSION.SDK_INT>=33)arrayOf(READ_MEDIA_IMAGES) else arrayOf(READ_EXTERNAL_STORAGE)
        "contacts"-> arrayOf(READ_CONTACTS)
        "calls"-> arrayOf(CALL_PHONE)
        "sms"->arrayOf(SEND_SMS)
        "history"->arrayOf(READ_CALL_LOG)
        "city"-> arrayOf(ACCESS_COARSE_LOCATION)
        "agenda"->arrayOf(READ_CALENDAR, WRITE_CALENDAR)
        "alerts"->if(Build.VERSION.SDK_INT>=33)arrayOf(POST_NOTIFICATIONS) else emptyArray()
        "mic"->arrayOf(RECORD_AUDIO)
        "torch"->arrayOf(CAMERA)
        else ->error("group")
    }
    fun has(c:Context,group:String)=permissions(group).all{c.checkSelfPermission(it)==0}
    fun nextEvent(c:Context,now:Long):String?{
        if(!has(c,"agenda"))return null
        return runCatching{
            val uri=CalendarContract.Instances.CONTENT_URI.buildUpon()
            ContentUris.appendId(uri,now)
            ContentUris.appendId(uri,now+3600000L)
            c.contentResolver.query(uri.build(),arrayOf("title","begin"),"begin > ? AND allDay=0 AND visible=1",arrayOf(now.toString()),"begin ASC")?.use{
                if(!it.moveToFirst())null else "«"+it.getString(0)+"» в "+SimpleDateFormat("HH:mm",Locale.getDefault()).format(Date(it.getLong(1)))
            }
        }.getOrNull()
    }
    fun recipient(query:String):String{
        val key=query.trim().lowercase()
        return mapOf("маме" to "Мама","папе" to "Папа","брату" to "Брат","сестре" to "Сестра","бабушке" to "Бабушка","дедушке" to "Дедушка","жене" to "Жена","мужу" to "Муж").getOrDefault(key,query.trim())
    }
    fun contact(c:Context,query:String):String{
        if(!has(c,"contacts"))return "Нет доступа к контактам. Разрешите его в разделе «Доступы»."
        val name=recipient(query).lowercase()
        val numbers=mutableSetOf<String>()

        c.contentResolver.query(ContactsContract.CommonDataKinds.Phone.CONTENT_URI,arrayOf("display_name","data1"),null,null,null)?.use{
            while(it.moveToNext()){
                val label=it.getString(0)?.trim()?:continue
                val number=it.getString(1)?.replace(Regex("""[\s()-]"""),"")?:continue
                if(!number.matches(Regex("[+]?[0-9]{3,15}")))continue
                if(label.lowercase()==name)numbers.add(number)

            }
        }
        val candidates=numbers
        return when(candidates.size){
            0->"Контакт не найден."
            1->candidates.single()
            else->"Найдено несколько номеров. Укажите полное имя или номер."
        }
    }
    private fun get(path:String):JSONObject{
        val conn=URL(path).openConnection() as HttpURLConnection
        conn.connectTimeout=6000;conn.readTimeout=8000
        conn.instanceFollowRedirects=false
        return try{conn.inputStream.bufferedReader().use{JSONObject(it.readText())}}finally{conn.disconnect()}
    }
    @Suppress("DEPRECATION")
    private fun city(c:Context):String{
        if(!has(c,"city"))return "Разрешите приблизительную геолокацию в разделе «Доступы»."
        val fix=c.getSystemService(LocationManager::class.java).getLastKnownLocation(LocationManager.NETWORK_PROVIDER)
            ?.takeIf{System.currentTimeMillis()-it.time<3600000L}?:return "Нет свежего местоположения. Можно спросить город по IP."
        val place=Geocoder(c,Locale("ru")).getFromLocation(fix.latitude,fix.longitude,1)?.firstOrNull()
        return place?.locality?:place?.subAdminArea?:"Город не определён."
    }
    fun process(c:Context,call:MethodCall):String{
        if(call.argument<String>("op")=="usage"){
            val id=call.argument<String>("id").orEmpty()
            return Desk.usage(c,id)
        }
        fun str(key:String)=call.argument<String>(key).orEmpty().trim()
        val s=Desk.load(c)
        fun details(row:JSONObject){
            if(row.optString("kind")=="Задача"){
                val parts=call.argument<List<String>>("parts").orEmpty().distinct().take(40)
                val checked=call.argument<List<String>>("checked").orEmpty().filter{it in parts}.distinct()
                row.put("priority",call.argument<Int>("priority")?:1).put("parts",JSONArray(parts)).put("checked",JSONArray(checked))
                if(parts.isNotEmpty())row.put("done",checked.size==parts.size)
            }
            if(row.optBoolean("daily")){
                val mode=(call.argument<Int>("repeatIndex")?:1).coerceIn(1,5)
                val due=row.getLong("due")
                val date=Calendar.getInstance().apply{timeInMillis=due}
                row.put("repeatIndex",mode).put("anchor",date.get(Calendar.DAY_OF_MONTH))
                if(!Agenda.accepts(date,mode))row.put("due",Agenda.next(due,due,mode,1))
            }else row.remove("repeatIndex")
        }
        when(call.method){
            "desk"->{
                when(str("op")){
                    "state"->Unit
                    "rule"->Routines.change(c,s,call)
                    "topic"->{
                        if(s.optBoolean("active")&&s.optBoolean("proactive",true)&&s.optBoolean("follow")){
                            val date=Calendar.getInstance().apply{
                                if(str("day")=="завтра")add(Calendar.DAY_OF_YEAR,1)
                                set(Calendar.HOUR_OF_DAY,18);set(Calendar.MINUTE,0);set(Calendar.SECOND,0)
                            }
                            s.put("topic",str("category")).put("when",maxOf(System.currentTimeMillis()+3600000L,date.timeInMillis))
                        }
                    }
                    "forgetTopic"->s.remove("topic")
                    "config"->{
                        if(call.hasArgument("active")) {
                            val active=call.argument<Boolean>("active")==true
                            require(!active||Desk.enabled(c))
                            s.put("active",active)
                            if(!active){Desk.clear(c,s);s.remove("topic");s.remove("key")}
                        }
                        for(k in listOf("from","until","gap","weekly","dailyLimit","earlyAlarm","rainCity","rainAlerts","focusTasks","batteryPing","taskPing","summary","follow","earbuds","agenda","proactive","name"))if(call.hasArgument(k))s.put(k,call.argument<Any>(k))
                        if(!s.optBoolean("follow")||!s.optBoolean("proactive",true))s.remove("topic")
                        if(call.hasArgument("key")){
                            if(str("key")!=s.optString("key"))Desk.clear(c,s)
                            s.put("key",str("key"))
                        }
                    }
                    "sync"->{
                        if(s.has("key") && s.optString("key").isNotEmpty() && str("key")!=s.optString("key")){
                            Desk.clear(c,s);s.put("key",str("key"))
                        }
                        s.put("name",str("name"))
                    }
                    "clear"->{Desk.clear(c,s);s.remove("topic");s.remove("name")}
                    "reset"->{Desk.clear(c,s);for(k in listOf("earbuds","undo","rules","key","name","topic","follow","agenda","proactive","from","until","gap","weekly","dailyLimit","earlyAlarm","rainCity","rainAlerts","focusTasks","batteryPing","taskPing","summary"))s.remove(k);s.put("active",false)}
                    "add"-> Desk.create(s,str("kind"),str("text"),call.argument<Number>("due")?.toLong()?:0L,call.argument<Boolean>("daily")==true).also{details(it)}
                    "part"->{
                        val row=Desk.items(s).single{it.getString("id")==str("id")}
                        val parts=row.getJSONArray("parts")
                        val checked=row.getJSONArray("checked")
                        val item=str("part")
                        require((0 until parts.length()).any{parts.getString(it)==item})
                        val found=(0 until checked.length()).firstOrNull{checked.getString(it)==item}
                        if(found!=null)checked.remove(found) else checked.put(item)
                        row.put("done",checked.length()==parts.length())
                        if(row.optBoolean("done"))row.put("completed",System.currentTimeMillis()) else row.remove("completed")
                    }
                    "edit"->{
                        val row=Desk.items(s).single{it.getString("id")==str("id")}
                        require(row.getString("kind")==str("kind") && str("text").length in 1..500)
                        val due=call.argument<Number>("due")?.toLong()?:0L
                        row.put("text",str("text")).put("due",due).put("daily",call.argument<Boolean>("daily")==true)
                        details(row)
                        if(due>0)row.put("done",false)
                        Desk.forgetRow(c,s,row.getString("id"))
                    }
                    "delete","toggle"->{
                        val i=Desk.items(s).indexOfFirst{it.optString("id")==str("id")}
                        require(i>=0)
                        val r=Desk.rows(s).getJSONObject(i)
                        if(str("op")=="delete"){
                            Desk.rows(s).remove(i)
                            Desk.forgetRow(c,s,r.getString("id"))
                        }
                        else {
                            r.put("done",!r.optBoolean("done"))
                            if(r.optBoolean("done"))r.put("completed",System.currentTimeMillis()) else r.remove("completed")
                            if(r.has("parts"))r.put("checked",if(r.optBoolean("done"))JSONArray(r.getJSONArray("parts").toString()) else JSONArray())
                        }
                    }
                    "sample"->{
                        require(Desk.enabled(c)&&s.optBoolean("active"))
                        val task=Desk.items(s).firstOrNull{!it.optBoolean("done") && it.optString("kind")=="Задача"}
                        Desk.send(c,s,if(task==null)"Я на связи. О чём напомнить? Например, «через 15 минут проверить почту»." else "Как продвигается задача «"+task.getString("text")+"»?",task)
                    }
                    else->error("operation")
                }
                if(s.optString("key").isEmpty()||!s.optBoolean("active"))s.remove("reserves")
                else if(str("op") in listOf("config","sync") && call.hasArgument("key")){
                    s.put("reserves",JSONArray(call.argument<List<String>>("reserves").orEmpty()))
                }
                if(str("op")!="state"){Desk.save(c,s);Desk.schedule(c,s)}
                val view=JSONObject(s.toString())
                view.optJSONArray("rules")?.let{a->for(i in 0 until a.length()){a.getJSONObject(i).remove("lat");a.getJSONObject(i).remove("lng")}}
                view.remove("places");view.remove("parking");view.remove("threads");view.remove("reserves");view.remove("key")
                view.put("ai",s.optString("key").isNotEmpty())
                view.put("allowed",Desk.enabled(c))
                for(group in listOf("contacts","calls","sms","history","city","agenda","alerts","mic","torch"))view.put("has_"+group,has(c,group))
                view.put("write",Settings.System.canWrite(c))
                view.put("policy",c.getSystemService(NotificationManager::class.java).isNotificationPolicyAccessGranted)
                val services=c.getSystemService(android.view.accessibility.AccessibilityManager::class.java)
                view.put("chatInstalled",services.installedAccessibilityServiceList.any{it.resolveInfo.serviceInfo.let{v->v.packageName==c.packageName && v.name==ChatSend::class.java.name}})
                view.put("chatSend",ChatSend.live!=null).put("chatEnabled",ChatSend.enabled(c))
                view.put("listener",Settings.Secure.getString(c.contentResolver,"enabled_notification_listeners").orEmpty().split(":").any{it.startsWith(c.packageName+"/")})
                return view.toString()
            }
            "recent_calls"->{
                if(!has(c,"history"))return "Разрешите журнал звонков в «Доступах», если Android это поддерживает."
                val lines=mutableListOf<String>()
                c.contentResolver.query(CallLog.Calls.CONTENT_URI,arrayOf("name","number","date"),"type=3",null,"date DESC")?.use{
                    while(lines.size<5&&it.moveToNext()){
                        val who=it.getString(0)?:"номер …"+it.getString(1).orEmpty().takeLast(4)
                        lines.add(who+" · "+SimpleDateFormat("dd.MM HH:mm",Locale.getDefault()).format(Date(it.getLong(2))))
                    }
                }
                return lines.joinToString("\n").ifBlank{"Пропущенных звонков нет."}
            }
            "apps"->{
                val pm=c.packageManager
                val apps=pm.queryIntentActivities(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER),0)
                    .filter{it.activityInfo.exported && it.activityInfo.packageName!=c.packageName}
                    .distinctBy{it.activityInfo.packageName}
                    .sortedByDescending{runCatching{pm.getPackageInfo(it.activityInfo.packageName,0).firstInstallTime}.getOrDefault(0)}
                return apps.take(12).joinToString(", "){it.loadLabel(pm).toString()}
            }
            "files"->{
                val result=mutableListOf<String>()
                val search=str("query")
                c.contentResolver.query(MediaStore.Files.getContentUri("external"),arrayOf("_display_name"),null,null,"date_modified DESC")?.use{
                    while(result.size<12 && it.moveToNext()){
                        val file=it.getString(0)?:continue
                        if(file.contains(search,true))result.add(file)
                    }
                }
                return result.joinToString("\n").ifBlank{"В доступных файлах совпадений нет. Можно прикрепить документ вручную."}
            }
            "exchange"->{
                val base=get("https://open.er-api.com/v6/latest/"+str("from").uppercase().filter{it in 'A'..'Z'}.take(3))
                val target=str("to").uppercase()
                val value=base.getJSONObject("rates").getDouble(target)*call.argument<Number>("amount")!!.toDouble()
                return String.format(Locale("ru"),"≈ %.2f %s",value,target)+" · "+base.optString("time_last_update_utc")+" · https://www.exchangerate-api.com/"
            }
            "track"->return Messages.track()
            "find_phone"->{
                val ring=android.media.RingtoneManager.getRingtone(c,android.media.RingtoneManager.getDefaultUri(android.media.RingtoneManager.TYPE_NOTIFICATION))
                ring.play()
                Handler(Looper.getMainLooper()).postDelayed({ring.stop()},5000)
                return "Воспроизведён системный сигнал с текущей громкостью."
            }
            "new_contact"->{
                val page=Intent(Intent.ACTION_INSERT,ContactsContract.Contacts.CONTENT_URI)
                    .putExtra(ContactsContract.Intents.Insert.NAME,str("name"))
                    .putExtra(ContactsContract.Intents.Insert.PHONE,str("number"))
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                c.startActivity(page)
                return "Проверьте и сохраните контакт в Android."
            }
            "edit_contact","chat_contact"->{
                val number=contact(c,str("name"))
                if(!number.matches(Regex("[+]?[0-9]{3,15}")))return number
                if(call.method=="chat_contact"){
                    c.startActivity(Intent(Intent.ACTION_SENDTO,Uri.fromParts("smsto",number,null)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    return "Открыт диалог в приложении SMS."
                }
                val uri=Uri.withAppendedPath(ContactsContract.PhoneLookup.CONTENT_FILTER_URI,Uri.encode(number))
                val id=c.contentResolver.query(uri,arrayOf("_id"),null,null,null)?.use{if(it.moveToFirst())it.getLong(0) else null}?:return "Не найден контакт."
                c.startActivity(Intent(Intent.ACTION_EDIT, ContentUris.withAppendedId(ContactsContract.Contacts.CONTENT_URI,id)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return "Открыт контакт для редактирования."
            }
            "dismiss_alarm"->{
                val page=Intent(AlarmClock.ACTION_DISMISS_ALARM).putExtra(AlarmClock.EXTRA_ALARM_SEARCH_MODE,AlarmClock.ALARM_SEARCH_MODE_NEXT).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                c.startActivity(page)
                return "Передан запрос на отмену следующего будильника."
            }
            "relative_volume","set_volume"->{
                val a=c.getSystemService(AudioManager::class.java)
                val stream=AudioManager.STREAM_MUSIC
                val before=a.getStreamVolume(stream)
                val max=a.getStreamMaxVolume(stream)
                require(!a.isVolumeFixed && max>0)
                val target=if(call.method=="set_volume"){
                    val percent=call.argument<Int>("percent")!!
                    require(percent in 0..100)
                    (percent*max+50)/100
                }else before+(if(str("direction")=="up")1 else -1)
                a.setStreamVolume(stream,target.coerceIn(0,max),AudioManager.FLAG_SHOW_UI)
                val now=a.getStreamVolume(stream)
                if(now!=before){
                    s.put("undo",JSONObject().put("volume",before).put("new",now).put("time",System.currentTimeMillis()))
                    Desk.save(c,s)
                }
                return "Громкость мультимедиа: "+((now*100+max/2)/max)+"%"
            }
            "shift_reminder"->{
                val r=Desk.items(s).lastOrNull{!it.optBoolean("done") && it.optLong("due")>0}?:return "Нет активного напоминания."
                val old=r.getLong("due")
                val minutes=call.argument<Int>("minutes")!!
                require(minutes in 1..43200)
                val updated=Calendar.getInstance().apply{timeInMillis=old;add(Calendar.MINUTE,minutes)}.timeInMillis
                r.put("due",updated)
                s.put("undo",JSONObject().put("id",r.getString("id")).put("old",old).put("new",updated).put("time",System.currentTimeMillis()))
                Desk.save(c,s);Desk.schedule(c,s)
                return "Перенесено: "+r.optString("text")+" · "+SimpleDateFormat("dd.MM HH:mm",Locale.getDefault()).format(Date(updated))
            }
            "undo_last"->{
                val op=s.optJSONObject("undo")?.takeIf{System.currentTimeMillis()-it.optLong("time") in 0..600000L}?:return "Нет доступной отмены за последние 10 минут."
                if(op.has("volume")){
                    val a=c.getSystemService(AudioManager::class.java)
                    if(a.getStreamVolume(3)!=op.optInt("new"))return "Громкость уже изменилась."
                    a.setStreamVolume(3,op.getInt("volume"),AudioManager.FLAG_SHOW_UI)
                }else{
                    val r=Desk.items(s).firstOrNull{it.optString("id")==op.optString("id")}?:return "Этой записи уже нет."
                    if(r.optLong("due")!=op.optLong("new")||r.optBoolean("done")||op.has("text")&&op.optString("text")!=r.optString("text"))return "Запись уже изменилась."
                    if(op.has("old"))r.put("due",op.getLong("old"))
                    else Desk.rows(s).remove(Desk.items(s).indexOf(r))
                }
                s.remove("undo");Desk.save(c,s);Desk.schedule(c,s)
                return "Последнее изменение отменено."
            }
            "lookup"->return contact(c,str("name"))
            "save_item","remind"->{
                val kind=if(call.method=="remind")"Напоминание" else str("kind")
                val minutes=call.argument<Int>("minutes")?:0
                val due=if(minutes>0)System.currentTimeMillis()+minutes*60000L else 0L
                if(due>0 && (!s.optBoolean("active")||!Desk.enabled(c)))return "Включите тихие сообщения в «Планах», затем повторите просьбу."
                val added=Desk.create(s,kind,str("text"),due,call.argument<String>("repeat")=="daily")
                s.put("undo",JSONObject().put("id",added.getString("id")).put("text",added.getString("text")).put("new",due).put("time",System.currentTimeMillis()))
                Desk.save(c,s);Desk.schedule(c,s)
                return if(due>0)"Напомню "+SimpleDateFormat("dd.MM в HH:mm",Locale.getDefault()).format(Date(due))+"." else "Добавлено в планы."
            }
            "list_items"->return Desk.items(s).filter{!it.optBoolean("done")&&it.optString("kind")==str("kind")}.take(15).joinToString("\n"){it.getString("text")}.ifBlank{"Список пуст."}
            "today_events"->{
                if(!has(c,"agenda"))return ""
                val now=System.currentTimeMillis()
                val tomorrow=Calendar.getInstance().apply{add(Calendar.DATE,1);set(Calendar.HOUR_OF_DAY,0);set(Calendar.MINUTE,0);set(Calendar.SECOND,0);set(Calendar.MILLISECOND,0)}
                val uri=CalendarContract.Instances.CONTENT_URI.buildUpon()
                ContentUris.appendId(uri,now)
                ContentUris.appendId(uri,tomorrow.timeInMillis)
                val lines=mutableListOf<String>()
                val format=SimpleDateFormat("HH:mm",Locale.getDefault())
                c.contentResolver.query(uri.build(),arrayOf("title","begin","allDay"),"visible=1 AND end>?",arrayOf(now.toString()),"begin ASC")?.use{
                    while(it.moveToNext()&&lines.size<15){
                        val time=if(it.getInt(2)==1)"Весь день" else format.format(Date(it.getLong(1)))
                        lines.add(time+" · "+it.getString(0).orEmpty().take(100))
                    }
                }
                return lines.joinToString("\n")
            }
            "next_event"->return if(has(c,"agenda"))nextEvent(c,System.currentTimeMillis())?:"В ближайший час нет встреч." else "Нет доступа к календарю."
            "city"->return city(c)
            "ip_city"->return get("https://ipwho.is/?lang=ru").getString("city")+" (приблизительно, по IP)"
            "forecast"->{
                val place=get("https://geocoding-api.open-meteo.com/v1/search?count=1&language=ru&name="+Uri.encode(str("city"))).getJSONArray("results").getJSONObject(0)
                val data=get("https://api.open-meteo.com/v1/forecast?timezone=auto&forecast_days=5&daily=temperature_2m_max,temperature_2m_min,precipitation_probability_max&latitude="+place.getDouble("latitude")+"&longitude="+place.getDouble("longitude")).getJSONObject("daily")
                return place.getString("name")+"\n"+(0..4).joinToString("\n"){i->
                    fun value(k:String)=data.getJSONArray(k).getString(i)
                    value("time")+": "+value("temperature_2m_min")+"…"+value("temperature_2m_max")+" °C, осадки "+value("precipitation_probability_max")+"%"
                }
            }
            "torch"->{
                val manager=c.getSystemService(CameraManager::class.java)
                val id=manager.cameraIdList.first{manager.getCameraCharacteristics(it).get(CameraCharacteristics.FLASH_INFO_AVAILABLE)==true}
                manager.setTorchMode(id,str("state")=="on")
                return if(str("state")=="on")"Фонарик включён." else "Фонарик выключен."
            }
            "media"->{
                val key=when(str("operation")){"next"->87;"previous"->88;"pause"->127;else->126}
                val audio=c.getSystemService(AudioManager::class.java)
                for(action in listOf(KeyEvent.ACTION_DOWN,KeyEvent.ACTION_UP))audio.dispatchMediaKeyEvent(KeyEvent(action,key))
                return "Команда передана плееру."
            }
            "dnd"->{
                val m=c.getSystemService(NotificationManager::class.java)
                if(!m.isNotificationPolicyAccessGranted)return "В разделе «Доступы» разрешите доступ к режиму «Не беспокоить»."
                m.setInterruptionFilter(if(str("state")=="on")NotificationManager.INTERRUPTION_FILTER_PRIORITY else NotificationManager.INTERRUPTION_FILTER_ALL)
                return "Запрос изменения режима передан Android."
            }
            "set_brightness"->{
                if(!Settings.System.canWrite(c))return "В разделе «Планы» разрешите изменять системные настройки."
                val percent=call.argument<Int>("percent")!!
                require(percent in 1..100)
                check(Settings.System.putInt(c.contentResolver,Settings.System.SCREEN_BRIGHTNESS_MODE,0))
                check(Settings.System.putInt(c.contentResolver,Settings.System.SCREEN_BRIGHTNESS,maxOf(3,percent*255/100)))
                return "Яркость "+percent+"%. Автояркость отключена."
            }
            "channel_volume"->{
                val stream=if(str("channel")=="alarm")AudioManager.STREAM_ALARM else AudioManager.STREAM_RING
                val audio=c.getSystemService(AudioManager::class.java)
                val n=call.argument<Int>("percent")!!
                require(n in 0..100)
                audio.setStreamVolume(stream,(audio.getStreamMaxVolume(stream)*n+50)/100,0)
                return "Уровень громкости: "+audio.getStreamVolume(stream)+" из "+audio.getStreamMaxVolume(stream)
            }
            "device_context"->{
                val audio=c.getSystemService(AudioManager::class.java)
                val net=c.getSystemService(android.net.ConnectivityManager::class.java)
                val caps=net.getNetworkCapabilities(net.activeNetwork)
                val transport=when{caps==null->"нет сети";caps.hasTransport(1)->"Wi-Fi";else->"другая сеть"}
                val headphones=audio.getDevices(AudioManager.GET_DEVICES_OUTPUTS).any{it.type in listOf(3,4,7,8,22,26)}
                return transport+", наушники: "+(if(headphones)"да" else "нет")+", музыка: "+(if(audio.isMusicActive)"играет" else "не играет")
            }
            "notifications"->return Messages.summary(c)
            "reply_message"->return Messages.reply(c,str("sender"),str("text"))
            else->error("unknown")
        }
    }
}
