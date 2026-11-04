package kr.krookim.davinci.audio;

public record AudioSettings(boolean enabled, int volume) {
    public AudioSettings {
        if (volume < 0 || volume > 100) throw new IllegalArgumentException("음량은 0~100입니다.");
    }
    public static AudioSettings defaults() { return new AudioSettings(true, 60); }
}
