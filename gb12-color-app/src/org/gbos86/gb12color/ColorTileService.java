package org.gbos86.gb12color;

import android.service.quicksettings.Tile;
import android.service.quicksettings.TileService;

public final class ColorTileService extends TileService {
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
    }

    private void refreshTile() {
        Tile tile = getQsTile();
        if (tile == null) {
            return;
        }
        int profile = ColorStore.getProfile(this);
        tile.setState(Tile.STATE_ACTIVE);
        tile.setLabel(getString(R.string.tile_label));
        try {
            tile.setSubtitle(ColorStore.getShortLabel(this, profile));
        } catch (Throwable ignored) {
        }
        tile.updateTile();
    }
}
