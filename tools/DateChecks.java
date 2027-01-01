import dev.orbit.atlas.NotificationDates;
import java.util.GregorianCalendar;
class DateChecks {
    public static void main(String[] args) {
        long today=new GregorianCalendar(2026,11,31,16,30).getTimeInMillis();
        String actual=NotificationDates.format("Брянск · 2026-12-30, 2026-12-31, 2027-01-01, 2027-01-02, 2027-01-03",today);
        if(!actual.equals("Брянск · вчера, сегодня, завтра, послезавтра, 3 января 2027"))throw new AssertionError(actual);
        String raw="2027-02-31 https://site.test/path/2026-12-31 2026-12-31T09:00";
        if(!NotificationDates.format(raw,today).equals(raw))throw new AssertionError();
        long jan=new GregorianCalendar(2027,0,1).getTimeInMillis();
        if(!NotificationDates.format("2027-01-04",jan).equals("4 января"))throw new AssertionError();
    }
}
