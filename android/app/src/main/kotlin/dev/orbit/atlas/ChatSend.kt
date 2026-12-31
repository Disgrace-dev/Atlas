package dev.orbit.atlas

import android.accessibilityservice.AccessibilityService
import android.app.KeyguardManager
import android.graphics.Rect
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo

// Only an in-process request with an exact chat header and matching draft may press Send.
class ChatSend: AccessibilityService() {
    companion object {
        @Volatile var live:ChatSend?=null
            private set
        fun enabled(c:android.content.Context)=runCatching{android.provider.Settings.Secure.getString(c.contentResolver,android.provider.Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES).orEmpty().split(':').any { android.content.ComponentName.unflattenFromString(it)==android.content.ComponentName(c,ChatSend::class.java) }}.getOrDefault(false)
    }
    private val handler=Handler(Looper.getMainLooper())
    private data class Pending(val pkg:String,val header:String,val text:String,val until:Long,val finish:(String)->Unit)
    private var request:Pending?=null
    private val poll=object:Runnable{
        override fun run(){
            val r=request?:return
            if(SystemClock.elapsedRealtime()>r.until || getSystemService(KeyguardManager::class.java).isDeviceLocked){
                finish("Не удалось проверить чат и текст. Проверьте открытый диалог перед отправкой.")
                return
            }
            if(runCatching{match(r)}.getOrDefault(false))return
            handler.postDelayed(this,250)
        }
    }
    fun begin(pkg:String,header:String,text:String,callback:(String)->Unit){
        require(pkg in setOf("org.telegram.messenger","com.whatsapp") && header.isNotBlank() && text.isNotBlank())
        finish("Отправка отменена")
        request=Pending(pkg,header,text,SystemClock.elapsedRealtime()+9000,callback)
        handler.postDelayed(poll,330)
    }
    fun finish(message:String){
        handler.removeCallbacks(poll)
        val r=request?:return
        request=null
        r.finish(message)
    }
    override fun onServiceConnected(){super.onServiceConnected();live=this}
    override fun onUnbind(intent:android.content.Intent?):Boolean{
        if(live===this)live=null
        finish("Android отключил службу отправки. Повторно включите её в специальных возможностях.")
        return super.onUnbind(intent)
    }
    override fun onInterrupt(){finish("Отправка прервана")}
    override fun onDestroy(){
        finish("Автоотправка отключена")
        if(live===this)live=null
        super.onDestroy()
    }
    override fun onAccessibilityEvent(event:AccessibilityEvent?){
        if(event==null)return
        val r=request?:return
        if(event.eventType==AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED && event.packageName?.toString()!=r.pkg)
            finish("Чат изменился, отправка отменена.")
    }
    // Only toolbar navigation. Never click chat items, message actions or arbitrary labels.
    fun navigate(pkg:String,control:String,reply:(String)->Unit){
        require(pkg in setOf("org.telegram.messenger","com.whatsapp"))
        val labels=when(control){
            "search"->setOf("поиск","search","поиск по чатам","search chats")
            "menu"->setOf("открыть меню","open navigation menu","ещё","еще","more options","другие опции")
            else->error("control")
        }
        val end=SystemClock.elapsedRealtime()+5000
        val owner=this
        handler.postDelayed(object:Runnable{
            override fun run(){
                if(live!==owner||request!=null||SystemClock.elapsedRealtime()>end||getSystemService(KeyguardManager::class.java).isDeviceLocked){
                    reply("Не удалось однозначно определить кнопку. Откройте нужный раздел вручную.");return
                }
                val button=runCatching{
                    val root=rootInActiveWindow?:return@runCatching null
                    if(root.packageName?.toString()!=pkg)return@runCatching null
                    val nodes=java.util.ArrayDeque<AccessibilityNodeInfo>()
                    nodes.add(root)
                    val found=mutableListOf<AccessibilityNodeInfo>()
                    var budget=220
                    while(nodes.isNotEmpty() && budget-- > 0){
                        val node=nodes.removeFirst()
                        val bounds=Rect()
                        node.getBoundsInScreen(bounds)
                        if(!node.isVisibleToUser||bounds.top>resources.displayMetrics.density*112)continue
                        if(node.isClickable&&node.isEnabled&&!node.isEditable&&node.contentDescription?.toString()?.trim()?.lowercase() in labels)found.add(node)
                        for(i in 0 until node.childCount)node.getChild(i)?.let{nodes.add(it)}
                    }
                    found.singleOrNull()
                }.getOrNull()
                if(button==null){handler.postDelayed(this,250);return}
                val ok=runCatching{button.performAction(AccessibilityNodeInfo.ACTION_CLICK)}.getOrDefault(false)
                reply(if(ok)"Мессенджер принял нажатие." else "Откройте раздел вручную.")
            }
        },450)
    }
    private fun match(r:Pending):Boolean{
        val root=rootInActiveWindow?:return false
        if(root.packageName?.toString()!=r.pkg)return false
        val bounds=Rect()
        root.getBoundsInScreen(bounds)
        val toolbarBottom=bounds.top+(resources.displayMetrics.density*112).toInt()
        var title=false
        var draft:Rect?=null
        val buttons=mutableListOf<AccessibilityNodeInfo>()
        val todo=java.util.ArrayDeque<AccessibilityNodeInfo>()
        todo.add(root)
        var budget=350
        while(todo.isNotEmpty() && budget-- > 0){
            val node=todo.removeFirst()
            if(!node.isVisibleToUser)continue
            val rect=Rect()
            node.getBoundsInScreen(rect)
            val id=node.viewIdResourceName.orEmpty().substringAfterLast('/')
            val desc=node.contentDescription?.toString()?.trim().orEmpty()
            if(!node.isEditable && rect.centerY()<toolbarBottom &&
                (r.pkg=="org.telegram.messenger" || id in setOf("conversation_contact_name","conversation_header","contact_name","conversation_contact")))
                title=title||node.text?.toString()?.trim().equals(r.header,true)||desc.equals(r.header,true)
            if(node.isEditable && node.isEnabled && node.text?.toString()==r.text){if(draft!=null)return false; draft=rect}
            if(node.isEnabled && node.isClickable && (id=="send"||desc.lowercase() in setOf("отправить","отправить сообщение","send","send message")))buttons.add(node)
            for(i in 0 until node.childCount)node.getChild(i)?.let{todo.add(it)}
        }
        val field=draft?:return false
        val button=buttons.singleOrNull()?:return false
        val b=Rect()
        button.getBoundsInScreen(b)
        if(!title || b.centerY() !in field.top-20..field.bottom+20 || b.centerX()<field.centerX() || request!==r)return false
        request=null
        val clicked=runCatching{button.performAction(AccessibilityNodeInfo.ACTION_CLICK)}.getOrDefault(false)
        r.finish(if(clicked)"Нажата кнопка отправки в чате «"+r.header+"». Доставка не подтверждена." else "Мессенджер не принял нажатие. Проверьте чат.")
        return true
    }
}
