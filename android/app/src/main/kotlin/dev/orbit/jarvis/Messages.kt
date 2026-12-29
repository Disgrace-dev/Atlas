package dev.orbit.jarvis

import android.app.*
import android.content.*
import android.service.notification.NotificationListenerService

class Messages:NotificationListenerService(){
    override fun onListenerConnected(){live=this}
    override fun onListenerDisconnected(){if(live===this)live=null}
    override fun onDestroy(){if(live===this)live=null;super.onDestroy()}
    companion object{
        @Volatile private var live:Messages?=null
        private fun list(c:Context)=live?.activeNotifications?.filter{
            it.packageName!=c.packageName && it.notification.category==Notification.CATEGORY_MESSAGE &&
                it.notification.flags and Notification.FLAG_GROUP_SUMMARY==0
        }?.sortedByDescending{it.postTime}
        fun track():String{
            val service=live?:return "Разрешите доступ к уведомлениям в «Планах»."
            val sessions=service.getSystemService(android.media.session.MediaSessionManager::class.java).getActiveSessions(ComponentName(service,Messages::class.java))
            val track=sessions.firstOrNull{it.playbackState?.state==android.media.session.PlaybackState.STATE_PLAYING}?.metadata?.description?:return "Активный трек не найден."
            return listOfNotNull(track.title,track.subtitle).joinToString(" · ")
        }
        fun summary(c:Context):String{
            val rows=list(c)?:return "Разрешите доступ к уведомлениям в «Планах»."
            return rows.take(8).joinToString("\n"){
                val e=it.notification.extras
                val text=e.getCharSequence(Notification.EXTRA_TEXT)?.toString().orEmpty()
                val filtered=if(Regex("(?i)парол|код|otp|банк|[0-9]{4,}").containsMatchIn(text))"Скрыто" else text.take(180)
                e.getCharSequence(Notification.EXTRA_TITLE).toString()+": "+filtered
            }.ifBlank{"Новых сообщений нет."}
        }
        fun reply(c:Context,sender:String,text:String):String{
            val rows=list(c)?.filter{it.notification.extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.equals(sender,true)==true}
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