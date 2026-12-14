package dev.youshiki.compat;

/** Command-line entry point for the desktop compatibility harness. */
public final class EngineProbe {
    private EngineProbe() {}

    public static void main(String[] args) {
        if (args.length > 0) {
            System.setProperty("youshiki.probe.apk", args[0]);
        }
        if (args.length > 1) {
            System.setProperty("youshiki.probe.work", args[1]);
        }
        System.out.println(app.youshiki.Engine.probeReport());
    }
}
