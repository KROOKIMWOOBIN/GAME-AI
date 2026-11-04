package kr.krookim.davinci.audio;

import javax.sound.sampled.*;
import java.util.*;
import java.util.concurrent.*;
import java.util.concurrent.atomic.AtomicLong;
import java.util.function.Consumer;

/** Device access and synthesis run off the EDT. Old queued sounds are invalidated on mute/navigation. */
public final class SoundManager implements AutoCloseable {
    public interface Output extends AutoCloseable {
        void play(byte[] pcm) throws Exception;
        void stopAll();
        @Override void close();
    }
    private final ThreadPoolExecutor executor;
    private final Output output;
    private final Consumer<AudioSettings> save;
    private final Map<SoundEffect, byte[]> bank = new EnumMap<>(SoundEffect.class);
    private final AtomicLong revision = new AtomicLong();
    private volatile AudioSettings settings;
    private volatile boolean available = true;
    private volatile boolean closed;

    public SoundManager(AudioSettings settings, Consumer<AudioSettings> save, Output output) {
        this.settings = Objects.requireNonNull(settings);
        this.save = Objects.requireNonNull(save);
        this.output = Objects.requireNonNull(output);
        executor = new ThreadPoolExecutor(1, 1, 0, TimeUnit.SECONDS, new ArrayBlockingQueue<>(12), task -> {
            var thread = new Thread(task, "davinci-sound"); thread.setDaemon(true); return thread;
        }, new ThreadPoolExecutor.AbortPolicy());
    }

    public static SoundManager forUser() {
        try {
            var store = AudioSettingsStore.forUser();
            return new SoundManager(store.load(), store::save, new ClipOutput());
        } catch (SecurityException ex) {
            return new SoundManager(AudioSettings.defaults(), ignored -> { }, new ClipOutput());
        }
    }

    public static SoundManager silent() {
        return new SoundManager(new AudioSettings(false, 0), ignored -> { }, new Output() {
            public void play(byte[] pcm) { }
            public void stopAll() { }
            public void close() { }
        });
    }

    public AudioSettings settings() { return settings; }
    public boolean available() { return available; }
    public void persist() { save.accept(settings); }
    public void preview() { available = true; play(SoundEffect.CORRECT); }

    public void setSettings(AudioSettings settings) {
        this.settings = Objects.requireNonNull(settings);
        stopAll();
    }

    public void play(SoundEffect effect) {
        if (closed || !available || !settings.enabled() || settings.volume() == 0) return;
        if (effect == SoundEffect.WIN || effect == SoundEffect.LOSE) stopAll();
        long token = revision.get();
        submit(() -> {
            var current = settings;
            if (closed || !available || token != revision.get() || !current.enabled() || current.volume() == 0) return;
            try {
                byte[] pcm = bank.computeIfAbsent(effect, SoundBank::synthesize);
                output.play(SoundBank.withVolume(pcm, current.volume()));
            } catch (Exception | LinkageError ex) {
                available = false;
                output.stopAll();
            }
        });
    }

    public void stopAll() {
        revision.incrementAndGet();
        executor.getQueue().clear();
        submit(output::stopAll);
    }

    private void submit(Runnable task) {
        if (closed) return;
        try { executor.execute(task); } catch (RejectedExecutionException ignored) { /* drop excess feedback */ }
    }

    /** Useful for deterministic checks; call only outside Swing's event thread. */
    public void awaitIdle(long timeout, TimeUnit unit) throws Exception {
        if (!closed) executor.submit(() -> { }).get(timeout, unit);
    }

    @Override public void close() {
        if (closed) return;
        closed = true;
        revision.incrementAndGet();
        executor.getQueue().clear();
        try { executor.execute(output::close); } catch (RejectedExecutionException ignored) { }
        executor.shutdown();
    }

    private static final class ClipOutput implements Output {
        private final List<Clip> clips = new ArrayList<>();
        @Override public void play(byte[] pcm) throws LineUnavailableException {
            clips.removeIf(clip -> !clip.isOpen());
            if (clips.size() >= 4) { var oldest = clips.removeFirst(); oldest.stop(); oldest.close(); }
            var clip = AudioSystem.getClip();
            try {
                clip.open(SoundBank.FORMAT, pcm, 0, pcm.length);
                clip.addLineListener(event -> { if (event.getType() == LineEvent.Type.STOP) clip.close(); });
                clips.add(clip);
                clip.start();
            } catch (RuntimeException | LineUnavailableException ex) { clip.close(); throw ex; }
        }
        @Override public void stopAll() {
            for (var clip : clips) { clip.stop(); clip.close(); }
            clips.clear();
        }
        @Override public void close() { stopAll(); }
    }
}
