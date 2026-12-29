package dev.orbit.jarvis

/** Decisions shared by scheduled checks and replies. No UI, speech or network. */
object PromptPolicy {
    fun canAsk(hour:Int, start:Int, end:Int, now:Long, last:Long, hours:Int):Boolean =
        hour in start until end && now-last>=hours*3600000L

    private val later=Regex("""(?:(?:напомни(?: мне)?|отложи) )?через (\d{1,3}) (минут[уы]?|мин|час|часа|часов)(?: (.+))?""")
    fun delay(text:String):Pair<Long,String>? {
        val m=later.matchEntire(text)?:return null
        val unit=if(m.groupValues[2].startsWith("час"))3600000L else 60000L
        return m.groupValues[1].toLong()*unit to m.groupValues[3]
    }
    fun complete(text:String,yesNoQuestion:Boolean):Boolean =
        text in listOf("готово","сделано","выполнено","сделал","сделала","купил","купила") ||
        (yesNoQuestion && text in listOf("да","ага","конечно"))
}
