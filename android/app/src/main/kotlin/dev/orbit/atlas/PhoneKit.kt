package dev.orbit.atlas

import android.app.*
import android.content.*
import android.graphics.*
import android.graphics.pdf.PdfDocument
import android.net.Uri
import android.os.*
import android.provider.*
import io.flutter.plugin.common.MethodCall
import java.util.*
import java.io.File

object PhoneKit {
    fun action(c:Activity,m:MethodCall):String{
        val cr=c.contentResolver
        val now=System.currentTimeMillis()
        val midnight=Calendar.getInstance().apply{set(Calendar.HOUR_OF_DAY,0);set(Calendar.MINUTE,0);set(Calendar.SECOND,0);set(Calendar.MILLISECOND,0)}.timeInMillis
        fun open(i:Intent){c.runOnUiThread{runCatching{c.startActivity(i)}.onFailure{android.widget.Toast.makeText(c,"Нет приложения для действия",0).show()}}}
        when(m.method){
            "park","parking","send_position"->{
                val s=Desk.load(c)
                if(m.method=="parking"){
                    val link=s.optString("parking")
                    if(link.isBlank())return "Сначала скажите «Запомни, где я припарковался»."
                    open(Intent(Intent.ACTION_VIEW,Uri.parse(link)))
                    return "Сохранённое место парковки · $link"
                }
                val here=Routines.fix(c)?:return "Нет свежей геопозиции. Разрешите геопозицию и откройте карты."
                val uri="https://maps.google.com/?q="+here.latitude+","+here.longitude
                if(m.method=="park"){
                    Desk.save(c,s.put("parking",uri))
                    return "Место парковки сохранено. Точность около "+here.accuracy.toInt()+" м."
                }
                open(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT,uri),"Выберите получателя"))
                return "Проверьте получателя и подтвердите отправку в приложении."
            }
            "traffic_today"->{
                val manager=c.getSystemService(android.app.usage.NetworkStatsManager::class.java)
                return listOf(1,0).joinToString("\n"){kind->
                    val label=if(kind==1)"Wi-Fi" else "Мобильная сеть"
                    runCatching{
                        val report=manager.querySummaryForDevice(kind,null,midnight,now)
                        "$label · "+(report.rxBytes+report.txBytes)/1000000+" МБ с полуночи"
                    }.getOrElse{"$label · проверьте доступ к статистике использования"}
                }
            }
            "screen_today","rare_apps"->{
                val manager=c.getSystemService(android.app.usage.UsageStatsManager::class.java)
                val rare=m.method=="rare_apps"
                val stats=manager.queryAndAggregateUsageStats(if(rare)now-2592000000L else midnight,now).values.filter{it.totalTimeInForeground>0}
                if(stats.isEmpty())return "Разрешите доступ к статистике использования в Android."
                val sorted=if(rare)stats.sortedBy{it.totalTimeInForeground} else stats.sortedByDescending{it.totalTimeInForeground}
                return (if(rare)"Меньше всего использовались за 30 дней" else "Сегодня приложения на экране примерно "+stats.sumOf{it.totalTimeInForeground}/60000+" мин")+sorted.take(8).joinToString("",""){v->
                    val label=runCatching{c.packageManager.getApplicationLabel(c.packageManager.getApplicationInfo(v.packageName,0)).toString()}.getOrDefault(v.packageName)
                    "\n"+label+" · "+v.totalTimeInForeground/60000+" мин"
                }
            }
            "frequent_callers","missed_one"->{
                if(!Devices.has(c,"history"))return "Нужен доступ к журналу звонков."
                val counts=linkedMapOf<String,Int>()
                val missed=m.method=="missed_one"
                cr.query(CallLog.Calls.CONTENT_URI,arrayOf("name","number","date"),if(missed)"type=3" else "type=1",null,"date DESC")?.use{
                    while(it.moveToNext()&&it.position<500){
                        val label=it.getString(0)?:"Номер …"+it.getString(1).orEmpty().takeLast(4)
                        if(missed)return label+" · "+android.text.format.DateFormat.format("dd.MM HH:mm",it.getLong(2))
                        counts[label]=(counts[label]?:0)+1
                    }
                }
                return counts.entries.sortedByDescending{it.value}.take(5).joinToString("\n"){"${it.key} · ${it.value} входящих"}.ifBlank{"Нет подходящих звонков."}
            }
            "cinema"->{
                if(!Settings.System.canWrite(c))return "Разрешите изменение системных настроек яркости в Android."
                val audio=c.getSystemService(android.media.AudioManager::class.java)
                val prefs=c.getSharedPreferences("cinema",0)
                val on=prefs.contains("brightness")
                val mode=Settings.System.SCREEN_BRIGHTNESS_MODE
                val screen=Settings.System.SCREEN_BRIGHTNESS
                if(!on)prefs.edit().putInt("brightness",Settings.System.getInt(cr,screen)).putInt("mode",Settings.System.getInt(cr,mode,0)).putInt("volume",audio.getStreamVolume(3)).commit()
                Settings.System.putInt(cr,mode,0)
                Settings.System.putInt(cr,screen,if(on)prefs.getInt("brightness",128)else 42)
                audio.setStreamVolume(3,if(on)prefs.getInt("volume",3)else audio.getStreamMaxVolume(3)/5,0)
                if(on){
                    Settings.System.putInt(cr,mode,prefs.getInt("mode",0))
                    prefs.edit().clear().apply()
                }
                return if(on)"Яркость и громкость восстановлены." else "Кино · яркость 16%, громкость 20%. Повтор команды вернёт прежние настройки."
            }
            "old_captures"->{
                if(Build.VERSION.SDK_INT<30)return "Для переноса скриншотов в корзину нужна версия Android 11 или новее."
                val collection=MediaStore.Images.Media.EXTERNAL_CONTENT_URI
                val uris=mutableListOf<Uri>()
                cr.query(collection,arrayOf("_id"),"date_added < ? AND (relative_path LIKE ? OR relative_path LIKE ?)",arrayOf(((now-2592000000L)/1000).toString(),"%Screenshots/%","%Скриншоты/%"),"date_added ASC")?.use{
                    while(uris.size<50&&it.moveToNext())uris.add(ContentUris.withAppendedId(collection,it.getLong(0)))
                }
                if(uris.isEmpty())return "Нет доступных скриншотов старше 30 дней."
                val request=MediaStore.createTrashRequest(cr,uris,true)
                c.runOnUiThread{runCatching{c.startIntentSenderForResult(request.intentSender,895,null,0,0,0)}}
                return "Проверьте выбор Android. В корзину предложено перенести до ${uris.size} снимков."
            }
            "home_note","charge_watch"->{
                val s=Desk.load(c)
                if(!s.optBoolean("active")||!Desk.enabled(c))return "Включите тихие сообщения в «Планах»."
                val home=m.method=="home_note"
                val rules=s.optJSONArray("rules")?:org.json.JSONArray()
                require(rules.length()<20)
                val rule=org.json.JSONObject().put("id",UUID.randomUUID().toString()).put("enabled",true).put("once",true).put("condition",0).put("minute",0)
                if(home){
                    val p=s.optJSONObject("places")?.optJSONObject("Дом")?:return "Сначала сохраните место «Дом» в контексте телефона."
                    rule.put("lat",p.getDouble("lat")).put("lng",p.getDouble("lon")).put("trigger",4).put("effect",0).put("text",m.argument<String>("text").orEmpty().take(140))
                }else rule.put("trigger",7).put("level",m.argument<Int>("percent")!!).put("effect",7).put("text","")
                rules.put(rule);s.put("rules",rules);Desk.save(c,s);Desk.schedule(c,s);Desk.tick(c,s)
                return if(home)"Напомню при следующем обнаружении дома. Android должен предоставить свежую позицию." else "Проверка заряда добавлена в правила. Уведомление может прийти с задержкой."
            }
        }
        error("unknown")
    }
    fun export(file:File,text:String){
        val doc=PdfDocument()
        try{
            val p=android.text.TextPaint(Paint.ANTI_ALIAS_FLAG).apply{textSize=14f}
            val layout=android.text.StaticLayout.Builder.obtain(text,0,text.length,p,510).setLineSpacing(3f,1f).build()
            var first=0
            var page=1
            while(first<layout.lineCount){
                val top=layout.getLineTop(first)
                var end=first+1
                while(end<layout.lineCount&&layout.getLineBottom(end)-top<744)end++
                val out=doc.startPage(PdfDocument.PageInfo.Builder(595,842,page++).create())
                val cv=out.canvas
                cv.translate(42f,46f)
                cv.clipRect(0,0,510,layout.getLineTop(end)-top)
                cv.translate(0f,-top.toFloat())
                layout.draw(cv)
                doc.finishPage(out)
                first=end
            }
            file.outputStream().use{doc.writeTo(it)}
        }finally{doc.close()}
    }
}