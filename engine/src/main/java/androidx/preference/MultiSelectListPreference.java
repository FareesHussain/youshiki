package androidx.preference;

import android.content.Context;
import java.util.LinkedHashSet;
import java.util.Set;

/** Multi-select preference. Entries are display names; values are the saved strings. */
public class MultiSelectListPreference extends DialogPreference {
    private CharSequence[] entries = new CharSequence[0];
    private CharSequence[] entryValues = new CharSequence[0];
    private Set<String> values = new LinkedHashSet<>();

    public MultiSelectListPreference(Context context) {
        super(context);
    }

    public CharSequence[] getEntries() {
        return entries == null ? new CharSequence[0] : entries;
    }

    public void setEntries(CharSequence[] value) {
        entries = value == null ? new CharSequence[0] : value;
    }

    public CharSequence[] getEntryValues() {
        return entryValues == null ? new CharSequence[0] : entryValues;
    }

    public void setEntryValues(CharSequence[] value) {
        entryValues = value == null ? new CharSequence[0] : value;
    }

    public Set<String> getValues() {
        return new LinkedHashSet<>(values);
    }

    public void setValues(Set<String> value) {
        values = value == null ? new LinkedHashSet<>() : new LinkedHashSet<>(value);
    }
}
