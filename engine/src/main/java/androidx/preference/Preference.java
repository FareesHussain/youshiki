package androidx.preference;

import android.content.Context;

/**
 * Minimal preference model used only for class compatibility during source execution.
 * It carries the metadata and the change callback that an extension sets up. The engine
 * renders no Android UI, so visibility and enabled flags are data for the app.
 */
public class Preference {
    /** Same descriptor as the Android API: {@code boolean onPreferenceChange(Preference, Object)}. */
    public interface OnPreferenceChangeListener {
        boolean onPreferenceChange(Preference preference, Object newValue);
    }

    private final Context context;
    private String key;
    private CharSequence title;
    private CharSequence summary;
    private Object defaultValue;
    private boolean visible = true;
    private boolean enabled = true;
    private OnPreferenceChangeListener changeListener;

    public Preference(Context context) {
        this.context = context;
    }

    public Context getContext() {
        return context;
    }

    public String getKey() {
        return key;
    }

    public void setKey(String value) {
        key = value;
    }

    public CharSequence getTitle() {
        return title;
    }

    public void setTitle(CharSequence value) {
        title = value;
    }

    public CharSequence getSummary() {
        return summary;
    }

    public void setSummary(CharSequence value) {
        summary = value;
    }

    public Object getDefaultValue() {
        return defaultValue;
    }

    public void setDefaultValue(Object value) {
        defaultValue = value;
    }

    public boolean isVisible() {
        return visible;
    }

    /** Kotlin reads {@code preference.isVisible} through this getter. */
    public boolean getVisible() {
        return visible;
    }

    public void setVisible(boolean value) {
        visible = value;
    }

    public boolean isEnabled() {
        return enabled;
    }

    public void setEnabled(boolean value) {
        enabled = value;
    }

    public void setOnPreferenceChangeListener(OnPreferenceChangeListener listener) {
        changeListener = listener;
    }

    /** Android semantics: no listener accepts the change. */
    public boolean callChangeListener(Object newValue) {
        return changeListener == null || changeListener.onPreferenceChange(this, newValue);
    }
}
