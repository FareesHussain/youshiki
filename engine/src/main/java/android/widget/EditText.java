package android.widget;

import android.content.Context;
import android.text.TextWatcher;

import java.util.ArrayList;
import java.util.List;

/**
 * Preference-input model for extension bytecode. It is not an Android view: the engine
 * renders no dialog and dispatches no text events. It records what a source's
 * OnBindEditTextListener sets, so the app can render the same input constraints.
 *
 * <p>It extends {@link TextView} because extension bytecode passes an EditText where a TextView
 * is declared, and the verifier rejects that when the hierarchy is missing. TextView owns the
 * text and the hint; this class adds the input constraints.</p>
 */
public class EditText extends TextView {
    private final List<TextWatcher> watchers = new ArrayList<>();
    private CharSequence error;
    private int inputType;
    private boolean singleLine;

    public EditText(Context context) {
        super(context);
    }

    public int getInputType() {
        return inputType;
    }

    public void setInputType(int value) {
        inputType = value;
    }

    public boolean isSingleLine() {
        return singleLine;
    }

    public void setSingleLine(boolean value) {
        singleLine = value;
    }

    public void setSingleLine() {
        singleLine = true;
    }

    public CharSequence getError() {
        return error;
    }

    public void setError(CharSequence value) {
        error = value;
    }

    /** Stored only. The engine never edits text, so a watcher cannot receive an event. */
    public void addTextChangedListener(TextWatcher watcher) {
        if (watcher != null && !watchers.contains(watcher)) {
            watchers.add(watcher);
        }
    }

    public void removeTextChangedListener(TextWatcher watcher) {
        watchers.remove(watcher);
    }
}
