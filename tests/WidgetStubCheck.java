package app.youshiki;

import android.content.Context;
import android.widget.EditText;
import android.widget.TextView;

/**
 * Local check for the widget stubs that extension preference dialogs use. No network.
 *
 * <pre>
 * javac -encoding UTF-8 -cp Java/YoushikiEngine.jar -d /tmp/widget-check \
 *   tests/WidgetStubCheck.java
 * java -cp /tmp/widget-check:Java/YoushikiEngine.jar app.youshiki.WidgetStubCheck
 * </pre>
 *
 * <p>MangaDex 1.6 calls {@code TextView.setText} with an EditText receiver. The bundled android
 * stubs threw {@code RuntimeException("Stub!")} and EditText did not extend TextView, so every
 * source preference screen failed with a VerifyError or a RuntimeException. This check holds
 * both repairs: the hierarchy, and text that round-trips.
 */
public final class WidgetStubCheck {
    private static int checks;

    public static void main(String[] args) {
        Context context = null;

        check(TextView.class.isAssignableFrom(EditText.class),
            "EditText extends TextView");

        EditText field = new EditText(context);
        field.setText("mangadex.org");
        check("mangadex.org".equals(field.getText().toString()), "setText/getText round-trip");
        check(field.length() == 12, "length follows the text");

        field.setHint("Host");
        check("Host".equals(field.getHint().toString()), "setHint/getHint round-trip");

        field.setText(null);
        check(field.getText().length() == 0, "null text becomes empty");

        field.setSingleLine();
        check(field.isSingleLine(), "setSingleLine sets the flag");
        field.setInputType(0x00000001);
        check(field.getInputType() == 0x00000001, "input type round-trip");
        field.setError("Required");
        check("Required".equals(field.getError().toString()), "error round-trip");

        TextView label = new TextView(context);
        label.setEnabled(false);
        check(!label.isEnabled(), "setEnabled follows the flag");
        label.setText("Chapter 1");
        check("Chapter 1".equals(label.getText().toString()), "plain TextView keeps text");

        System.out.println("[check] PASS: " + checks + " widget stub checks");
    }

    private static void check(boolean condition, String name) {
        if (!condition) {
            System.out.println("[check] FAIL: " + name);
            System.exit(1);
        }
        checks += 1;
        System.out.println("[check] ok: " + name);
    }

    private WidgetStubCheck() {}
}
