package android.service.quicksettings;

public final class Tile {
    public static final int STATE_UNAVAILABLE = 0;
    public static final int STATE_INACTIVE = 1;
    public static final int STATE_ACTIVE = 2;

    public void setState(int state) {}
    public void setLabel(CharSequence label) {}
    public void setSubtitle(CharSequence subtitle) {}
    public void setContentDescription(CharSequence contentDescription) {}
    public void setStateDescription(CharSequence stateDescription) {}
    public void updateTile() {}
}
