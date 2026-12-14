package androidx.preference;

import android.content.Context;

/** Switch preference. State is kept in {@link TwoStatePreference}. */
public class SwitchPreferenceCompat extends TwoStatePreference {
    public SwitchPreferenceCompat(Context context) {
        super(context);
    }
}
