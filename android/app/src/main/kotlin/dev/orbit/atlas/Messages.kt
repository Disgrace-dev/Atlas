package dev.orbit.atlas

import android.app.*
import android.content.*
import android.service.notification.NotificationListenerService

class Messages:NotificationListenerService(){
    override fun onListenerConnected(){live=this}
    override fun onListenerDisconnected(){if(live===this)live=null}
    override fun onDestroy(){if(live===this)live=null;super.onDestroy()}
    override fun onNotificationPosted(n:android.service.notification.StatusBarNotification){
        if(n.packageName !in listOf("android","com.android.systemui","com.android.bluetooth","com.google.android.gms","com.samsung.accessory","com.xiaomi.wearable"))return
        val e=n.notification.extras
        val content=e.getCharSequence(Notification.EXTRA_TITLE).toString()+" "+e.getCharSequence(Notification.EXTRA_TEXT)
        if(!Regex("наушник|гарнитур|headphone|earbud|airpods|galaxy buds|headset",RegexOption.IGNORE_CASE).containsMatchIn(content))return
        val percent=Regex("""(?<!\d)(\d{1,2})\s*%""").find(content)?.groupValues?.get(1)?.toIntOrNull()?:return
        if(percent>15)return
        val c=applicationContext
        Desk.queue.execute{runCatching{
            val s=Desk.load(c)
            if(!s.optBoolean("active")||!s.optBoolean("proactive",true)||!s.optBoolean("earbuds")||!Desk.enabled(c))return@runCatching
            val now=System.currentTimeMillis()
            if(now-s.optLong("earTime")<12*3600000L)return@runCatching
            if(!PromptPolicy.canAsk(java.util.Calendar.getInstance().get(java.util.Calendar.HOUR_OF_DAY),s.optInt("from",9),s.optInt("until",21),now,s.optLong("last"),s.optInt("gap",4)))return@runCatching
            if(!Desk.budget(s))return@runCatching
            Desk.count(s);s.put("last",now).put("earTime",now)
            Desk.send(c,s,"Судя по уведомлению телефона, у наушников осталось $percent% заряда. Пора зарядить?")
        }}
    }
    companion object{
        @Volatile private var live:Messages?=null
        private fun list(c:Context)=live?.activeNotifications?.filter{
            it.packageName!=c.packageName && it.notification.category==Notification.CATEGORY_MESSAGE &&
                it.notification.flags and Notification.FLAG_GROUP_SUMMARY==0
        }?.sortedByDescending{it.postTime}
        fun track():String{
            val service=live?:return "Разрешите доступ к уведомлениям в «Доступах»."
            val sessions=service.getSystemService(android.media.session.MediaSessionManager::class.java).getActiveSessions(ComponentName(service,Messages::class.java))
            val track=sessions.firstOrNull{it.playbackState?.state==android.media.session.PlaybackState.STATE_PLAYING}?.metadata?.description?:return "Активный трек не найден."
            return listOfNotNull(track.title,track.subtitle).joinToString(" · ")
        }
        fun dismissApp(app:String):String {
            val service=live?:return "Нет доступа к уведомлениям. Откройте «Доступы»."
            val pkg=mapOf("Telegram" to "org.telegram.messenger","WhatsApp" to "com.whatsapp","VK" to "com.vkontakte.android","MAX" to "ru.oneme.app")[app]?:return "Уточните приложение."
            val matches=service.activeNotifications.orEmpty().filter{it.packageName==pkg && it.isClearable && !it.isOngoing}
            matches.forEach{service.cancelNotification(it.key)}
            return "Уведомлений к удалению из шторки: "+matches.size+". Сообщения в чатах сохранены."
        }
        fun recent(c:Context,person:String):String{
            val rows=list(c)?:return "Разрешите чтение уведомлений в разделе «Доступы»."
            val matches=rows.filter{it.notification.extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.equals(Devices.recipient(person),true)==true}
            return matches.sortedByDescending{it.postTime}.take(5).joinToString("\n"){
                val e=it.notification.extras
                val body=e.getCharSequence(Notification.EXTRA_TEXT)?.toString().orEmpty()
                if(Regex("(?i)парол|код|otp|банк|[0-9]{4,}").containsMatchIn(body))"Скрыто" else body.take(350)
            }.ifBlank{"Нет доступных уведомлений с таким именем."}
        }
        fun summary(c:Context):String{
            val rows=list(c)?:return "Разрешите доступ к уведомлениям в «Доступах»."
            return rows.take(8).joinToString("\n"){
                val e=it.notification.extras
                val text=e.getCharSequence(Notification.EXTRA_TEXT)?.toString().orEmpty()
                val filtered=if(Regex("(?i)парол|код|otp|банк|[0-9]{4,}").containsMatchIn(text))"Скрыто" else text.take(180)
                e.getCharSequence(Notification.EXTRA_TITLE).toString()+": "+filtered
            }.ifBlank{"Новых сообщений нет."}
        }
        fun reply(c:Context,sender:String,text:String,app:String?=null):String{
            val rows=list(c)?.filter{app==null||it.packageName==app}?.filter{it.notification.extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.equals(sender,true)==true}
            val msg=rows?.singleOrNull()?:return "Нет однозначного уведомления от этого отправителя."
            val act=msg.notification.actions?.singleOrNull{a->a.remoteInputs?.any{it.allowFreeFormInput}==true}?:return "В уведомлении нет доступного ответа."
            val input=act.remoteInputs.first{it.allowFreeFormInput}
            val intent=Intent()
            RemoteInput.addResultsToIntent(arrayOf(input),intent,android.os.Bundle().apply{putCharSequence(input.resultKey,text)})
            act.actionIntent.send(c,0,intent)
            return "Ответ передан приложению."
        }
    }
}