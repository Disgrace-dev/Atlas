package dev.orbit.atlas

import java.util.Calendar

object Agenda {
    fun next(start:Long, after:Long, mode:Int, anchor:Int):Long {
        require(mode in 1..5)
        val time=Calendar.getInstance().apply{timeInMillis=start}
        do {
            when(mode){
                4->time.add(Calendar.DAY_OF_YEAR,7)
                5->{
                    time.set(Calendar.DAY_OF_MONTH,1)
                    time.add(Calendar.MONTH,1)
                    time.set(Calendar.DAY_OF_MONTH,minOf(anchor,time.getActualMaximum(Calendar.DAY_OF_MONTH)))
                }
                else->time.add(Calendar.DAY_OF_YEAR,1)
            }
        }while(time.timeInMillis<=after || !accepts(time,mode))
        return time.timeInMillis
    }
    fun accepts(c:Calendar,mode:Int):Boolean {
        val weekend=c.get(Calendar.DAY_OF_WEEK) in listOf(Calendar.SATURDAY,Calendar.SUNDAY)
        return when(mode){2->!weekend;3->weekend;else->true}
    }
}
