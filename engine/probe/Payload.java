package app.youshiki;

/** Lives only in the separate payload JAR, never on the engine class path. */
public final class Payload {
    private Payload() { }

    public static String value() {
        return "youshiki-payload-ok";
    }
}
