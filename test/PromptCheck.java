import dev.orbit.jarvis.PromptPolicy;

class PromptCheck {
    static void check(boolean value) {
        if (!value) throw new AssertionError();
    }
    public static void main(String[] args) {
        var policy = PromptPolicy.INSTANCE;
        for (int hour = 0; hour < 24; hour++) {
            for (int start : new int[]{8,9,10}) {
                for (int interval : new int[]{2,4,8}) {
                    long due = interval * 3600000L;
                    check(policy.canAsk(hour,start,start+12,due,0,interval) ==
                            (hour >= start && hour < start+12));
                    check(!policy.canAsk(hour,start,start+12,due-1,0,interval));
                }
            }
        }
        check(policy.delay("через 15 минут").getFirst() == 900000L);
        check(policy.delay("напомни мне через 2 часа поесть").getFirst() == 7200000L);
        check(policy.delay("напомни мне через 2 часа поесть").getSecond().equals("поесть"));
        check(policy.delay("не напоминай через 15 минут") == null);
        check(policy.complete("да",true));
        check(!policy.complete("да",false));
        check(policy.complete("сделала",false));
        check(!policy.complete("не готово",true));
        System.out.println("440 checks passed");
    }
}
