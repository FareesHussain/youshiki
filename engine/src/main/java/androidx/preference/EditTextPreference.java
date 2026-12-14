package androidx.preference;

import android.content.Context;
import android.widget.EditText;

/**
 * Text preference. The saved value lives in the source's SharedPreferences; the engine reads
 * and writes it there and keeps {@link #getText()} as the widget value.
 */
public class EditTextPreference extends DialogPreference {
    /**
     * Exact Android descriptor: {@code void onBindEditText(android.widget.EditText)}.
     * javap of the pinned Komga, Kavita, LANraragi and Tachidesk extensions shows this
     * parameter type and their setInputType/addTextChangedListener calls on it.
     */
    public interface OnBindEditTextListener {
        void onBindEditText(EditText editText);
    }

    private String text;
    private OnBindEditTextListener onBindEditTextListener;

    public EditTextPreference(Context context) {
        super(context);
    }

    public String getText() {
        return text;
    }

    public void setText(String value) {
        text = value;
    }

    public OnBindEditTextListener getOnBindEditTextListener() {
        return onBindEditTextListener;
    }

    public void setOnBindEditTextListener(OnBindEditTextListener listener) {
        onBindEditTextListener = listener;
    }
}
