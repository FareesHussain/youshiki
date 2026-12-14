package androidx.preference;

import android.content.Context;

/** Two-state preference base. Both switch and check box use this state. */
public class TwoStatePreference extends Preference {
    private boolean checked;

    public TwoStatePreference(Context context) {
        super(context);
    }

    public boolean isChecked() {
        return checked;
    }

    public void setChecked(boolean value) {
        checked = value;
    }
}
