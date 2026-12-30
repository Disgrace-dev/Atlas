import dev.orbit.atlas.Agenda;
import java.time.*;
import java.util.TimeZone;

class AgendaCheck {
    static long at(String s){
        return LocalDateTime.parse(s).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli();
    }
    static void check(int mode,String start,String after,String expected){
        long result=Agenda.INSTANCE.next(at(start),at(after),mode,31);
        if(result!=at(expected))throw new AssertionError(mode+" "+Instant.ofEpochMilli(result));
    }
    public static void main(String[] args){
        TimeZone.setDefault(TimeZone.getTimeZone("Europe/Berlin"));
        check(1,"2026-03-28T09:00","2026-03-28T09:01","2026-03-29T09:00");
        check(2,"2026-03-27T09:00","2026-03-27T09:01","2026-03-30T09:00");
        check(3,"2026-03-29T09:00","2026-03-29T09:01","2026-04-04T09:00");
        check(4,"2026-03-27T09:00","2026-04-05T09:01","2026-04-10T09:00");
        check(5,"2028-01-31T09:00","2028-01-31T09:00","2028-02-29T09:00");
        check(5,"2028-02-29T09:00","2028-02-29T09:00","2028-03-31T09:00");
    }
}
