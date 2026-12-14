package androidx.preference;

import android.content.Context;

/** Dialog preference base. The engine keeps the dialog text as data and shows no dialog. */
public abstract class DialogPreference extends Preference {
    private CharSequence dialogTitle;
    private CharSequence dialogMessage;

    public DialogPreference(Context context) {
        super(context);
    }

    public CharSequence getDialogTitle() {
        return dialogTitle;
    }

    public void setDialogTitle(CharSequence value) {
        dialogTitle = value;
    }

    public CharSequence getDialogMessage() {
        return dialogMessage;
    }

    public void setDialogMessage(CharSequence value) {
        dialogMessage = value;
    }
}
