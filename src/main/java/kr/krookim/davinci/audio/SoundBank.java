package kr.krookim.davinci.audio;

import javax.sound.sampled.AudioFormat;

/** Original, deterministically synthesized chimes: no downloads or third-party recordings. */
public final class SoundBank {
    public static final AudioFormat FORMAT = new AudioFormat(22_050, 16, 1, true, false);
    private record Note(double hz, double start, double duration, double gain) { }
    private SoundBank() { }
    private static Note n(double hz, double start, double duration) { return new Note(hz, start, duration, 0.34); }

    public static byte[] synthesize(SoundEffect effect) {
        Note[] notes = switch (effect) {
            case CLICK -> new Note[]{n(940, 0, .035)};
            case DRAW -> new Note[]{n(660, 0, .08), n(990, .045, .09)};
            case PLACE -> new Note[]{n(350, 0, .065), new Note(700, 0, .04, .10)};
            case START -> new Note[]{n(523.25, 0, .15), n(659.25, .07, .15), n(783.99, .14, .24)};
            case CORRECT -> new Note[]{n(783.99, 0, .14), n(1046.50, .08, .23)};
            case INCORRECT -> new Note[]{n(293.66, 0, .15), n(220, .09, .22)};
            case WIN -> new Note[]{n(523.25, 0, .17), n(659.25, .09, .17), n(783.99, .18, .17),
                    n(1046.50, .29, .38), new Note(1318.51, .29, .38, .16)};
            case LOSE -> new Note[]{n(392, 0, .17), n(329.63, .11, .17), n(261.63, .22, .30)};
        };
        double duration = 0;
        for (var note : notes) duration = Math.max(duration, note.start() + note.duration());
        int samples = (int) Math.ceil(duration * FORMAT.getSampleRate()) + 1;
        byte[] pcm = new byte[samples * 2];
        for (int i = 0; i < samples; i++) {
            double time = i / (double) FORMAT.getSampleRate(), mixed = 0;
            for (var note : notes) {
                double t = time - note.start();
                if (t < 0 || t >= note.duration()) continue;
                double attack = Math.min(1, t / .004);
                double release = Math.min(1, (note.duration() - t) / .02);
                double envelope = attack * release * Math.exp(-3.0 * t / note.duration());
                double wave = Math.sin(2 * Math.PI * note.hz() * t)
                        + .20 * Math.sin(4 * Math.PI * note.hz() * t);
                mixed += wave * envelope * note.gain();
            }
            short value = (short) Math.round(Math.clamp(mixed, -.95, .95) * Short.MAX_VALUE);
            pcm[i * 2] = (byte) value;
            pcm[i * 2 + 1] = (byte) (value >> 8);
        }
        return pcm;
    }

    public static byte[] withVolume(byte[] original, int volume) {
        if (volume < 0 || volume > 100) throw new IllegalArgumentException("음량은 0~100입니다.");
        byte[] scaled = new byte[original.length];
        for (int i = 0; i < original.length; i += 2) {
            short sample = (short) ((original[i] & 0xff) | (original[i + 1] << 8));
            short value = (short) Math.round(sample * volume / 100.0);
            scaled[i] = (byte) value; scaled[i + 1] = (byte) (value >> 8);
        }
        return scaled;
    }
}
