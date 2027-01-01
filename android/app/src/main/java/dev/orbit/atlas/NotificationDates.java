package dev.orbit.atlas;

import java.text.SimpleDateFormat;
import java.util.Calendar;
import java.util.Date;
import java.util.Locale;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

// Display only. Store the original date so it can be re-evaluated when a thread is updated.
public final class NotificationDates {
    private static final Pattern DAY = Pattern.compile("(?<![\\p{L}\\d/_.?=&-])\\d{4}-\\d{2}-\\d{2}(?![\\p{L}\\d/_-])");
    private static final String[] NEAR = {"вчера","сегодня","завтра","послезавтра"};
    private NotificationDates() {}

    public static String format(String text, long now) {
        Matcher matches = DAY.matcher(text);
        if (!matches.find()) return text;
        SimpleDateFormat iso = new SimpleDateFormat("yyyy-MM-dd", Locale.ROOT);
        iso.setLenient(false);
        Calendar clock = Calendar.getInstance();
        clock.setTimeInMillis(now);
        int year = clock.get(Calendar.YEAR);
        String[] days = new String[4];
        clock.add(Calendar.DATE, -1);
        for (int i=0; i<days.length; i++) {
            days[i] = iso.format(clock.getTime());
            clock.add(Calendar.DATE,1);
        }
        StringBuffer result = new StringBuffer();
        do {
            String raw = matches.group();
            String label = raw;
            try {
                Date day = iso.parse(raw);
                clock.setTime(day);
                label = new SimpleDateFormat(clock.get(Calendar.YEAR)==year ? "d MMMM" : "d MMMM yyyy",Locale.forLanguageTag("ru")).format(day);
                for (int i=0; i<days.length; i++) if (days[i].equals(raw)) label = NEAR[i];
                if (matches.start()==0 || text.charAt(matches.start()-1)=='\n')
                    label = Character.toUpperCase(label.charAt(0))+label.substring(1);
            } catch (java.text.ParseException ignored) {}
            matches.appendReplacement(result,Matcher.quoteReplacement(label));
        } while(matches.find());
        return matches.appendTail(result).toString();
    }
}
