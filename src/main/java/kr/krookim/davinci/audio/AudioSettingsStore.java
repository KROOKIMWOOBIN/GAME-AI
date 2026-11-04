package kr.krookim.davinci.audio;

import java.util.prefs.*;

/** Sound preferences only; no game state or private hands are stored. */
public final class AudioSettingsStore {
    private final Preferences preferences;
    public AudioSettingsStore(Preferences preferences) { this.preferences = preferences; }
    public static AudioSettingsStore forUser() {
        return new AudioSettingsStore(Preferences.userRoot().node("kr/krookim/davinci/audio"));
    }
    public AudioSettings load() {
        try {
            return new AudioSettings(preferences.getBoolean("enabled", true),
                    Math.clamp(preferences.getInt("volume", 60), 0, 100));
        } catch (SecurityException | IllegalStateException ex) { return AudioSettings.defaults(); }
    }
    public void save(AudioSettings settings) {
        try {
            preferences.putBoolean("enabled", settings.enabled());
            preferences.putInt("volume", settings.volume());
            preferences.flush();
        } catch (SecurityException | IllegalStateException | BackingStoreException ignored) {
            // Restricted environments can still use the settings for the current session.
        }
    }
}
