package android.content;

/** Part of the minimal Android surface. Extensions catch this type, so it must link. */
public class ActivityNotFoundException extends RuntimeException {
    public ActivityNotFoundException() {
        super();
    }

    public ActivityNotFoundException(String message) {
        super(message);
    }
}
