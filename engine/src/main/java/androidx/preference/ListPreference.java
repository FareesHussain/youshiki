package androidx.preference;

import android.content.Context;

/** Single-choice list preference. The saved value is one entry value string. */
public class ListPreference extends DialogPreference {
    private CharSequence[] entries = new CharSequence[0];
    private CharSequence[] entryValues = new CharSequence[0];
    private String value;

    public ListPreference(Context context) {
        super(context);
    }

    public CharSequence[] getEntries() {
        return entries == null ? new CharSequence[0] : entries;
    }

    public void setEntries(CharSequence[] entries) {
        this.entries = entries == null ? new CharSequence[0] : entries;
    }

    public CharSequence[] getEntryValues() {
        return entryValues == null ? new CharSequence[0] : entryValues;
    }

    public void setEntryValues(CharSequence[] entryValues) {
        this.entryValues = entryValues == null ? new CharSequence[0] : entryValues;
    }

    public String getValue() {
        return value;
    }

    public void setValue(String value) {
        this.value = value;
    }
}
