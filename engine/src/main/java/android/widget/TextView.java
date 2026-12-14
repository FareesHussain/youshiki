package android.widget;

import android.content.Context;
import android.graphics.Typeface;
import android.text.Editable;
import android.text.InputFilter;
import android.util.AttributeSet;

/**
 * Text model for extension bytecode. The engine draws no Android view, so a TextView stores the
 * text and the hint and reports the settings a preference dialog writes. The bundled android
 * stubs threw "Stub!" from setText, which made every source preference screen fail, and
 * EditText must extend this class for the verifier to accept an EditText where a TextView is
 * declared.
 */
public class TextView extends android.view.View {
    private CharSequence text = "";
    private CharSequence hint = "";
    private InputFilter[] filters = new InputFilter[0];
    private Typeface typeface;
    private float textSize = 14f;
    private int textColor;
    private boolean enabled = true;

    public TextView(Context context) {
        super(context);
    }

    public TextView(Context context, AttributeSet attrs) {
        super(context, attrs);
    }

    public TextView(Context context, AttributeSet attrs, int defStyle) {
        super(context, attrs, defStyle);
    }

    public final CharSequence getText() {
        return text;
    }

    public final void setText(CharSequence value) {
        text = value == null ? "" : value;
    }

    public int length() {
        return text.length();
    }

    public Editable getEditableText() {
        return null;
    }

    public final CharSequence getHint() {
        return hint;
    }

    public final void setHint(CharSequence value) {
        hint = value == null ? "" : value;
    }

    public InputFilter[] getFilters() {
        return filters;
    }

    public void setFilters(InputFilter[] value) {
        filters = value == null ? new InputFilter[0] : value;
    }

    public Typeface getTypeface() {
        return typeface;
    }

    public void setTypeface(Typeface value, int style) {
        typeface = value;
    }

    public float getTextSize() {
        return textSize;
    }

    public void setTextSize(float size) {
        textSize = size;
    }

    public void setTextSize(int unit, float size) {
        textSize = size;
    }

    public int getCurrentTextColor() {
        return textColor;
    }

    public void setTextColor(int color) {
        textColor = color;
    }

    public boolean isEnabled() {
        return enabled;
    }

    public void setEnabled(boolean value) {
        enabled = value;
    }
}
