package androidx.preference;

import android.content.Context;
import java.util.ArrayList;
import java.util.List;

/** Minimal PreferenceScreen. Extensions fill it in setupPreferenceScreen. */
public class PreferenceScreen extends Preference {
    private final List<Preference> preferences = new ArrayList<>();

    public PreferenceScreen(Context context) {
        super(context);
    }

    /** The Android API returns boolean; extensions compiled against it call this descriptor. */
    public boolean addPreference(Preference preference) {
        return preference != null && preferences.add(preference);
    }

    public List<Preference> getPreferences() {
        return preferences;
    }
}
