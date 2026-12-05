package org.gbos86.gb12color;

import android.service.quicksettings.Tile;
import android.service.quicksettings.TileService;
import android.widget.Toast;

public final class ColorTileService extends TileService {
    private Toast activeToast;

    @Override
    public void onStartListening() {
        refreshTile();
    }

    @Override
    public void onClick() {
        int cur = ColorStore.getProfile(this);
        int next = ColorStore.cyclePrimary(cur);
        ColorStore.setProfile(this, next);
        refreshTile();
        if (activeToast != null) {
            activeToast.cancel();
        }
        activeToast = Toast.makeText(
            getApplicationContext(),
            getString(R.string.toast_switched, ColorStore.getShortLabel(this, next)),
            Toast.LENGTH_SHORT
        );
        activeToast.show();
    }

    private void refreshTile() {
        Tile tile = getQsTile();
        if (tile == null) {
            return;
        }
        int profile = ColorStore.getProfile(this);
        String shortLabel = ColorStore.getShortLabel(this, profile);
        String labelWithMode = getString(R.string.tile_content_desc, shortLabel);
        tile.setState(Tile.STATE_ACTIVE);
        tile.setLabel(labelWithMode);
        tile.setContentDescription(labelWithMode);
        try {
            tile.setSubtitle(getString(R.string.tile_subtitle_hint));
        } catch (Throwable ignored) {
        }
        try {
            tile.setStateDescription(shortLabel);
        } catch (Throwable ignored) {
        }
        tile.updateTile();
    }
}
