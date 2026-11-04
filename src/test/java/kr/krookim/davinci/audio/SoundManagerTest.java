package kr.krookim.davinci.audio;

import org.junit.jupiter.api.*;
import javax.sound.sampled.LineUnavailableException;
import javax.swing.SwingUtilities;
import java.util.*;
import java.util.concurrent.*;
import java.util.concurrent.atomic.*;
import java.util.prefs.Preferences;
import static org.junit.jupiter.api.Assertions.*;

class SoundManagerTest {
    private static class Output implements SoundManager.Output {
        final List<byte[]> played = new CopyOnWriteArrayList<>();
        final CountDownLatch closed = new CountDownLatch(1);
        final AtomicInteger stops = new AtomicInteger();
        @Override public void play(byte[] pcm) throws Exception { played.add(pcm); }
        @Override public void stopAll() { stops.incrementAndGet(); }
        @Override public void close() { closed.countDown(); }
    }

    private double rms(byte[] pcm) {
        double sum = 0;
        for (int i = 0; i < pcm.length; i += 2) {
            short v = (short) ((pcm[i] & 255) | (pcm[i + 1] << 8)); sum += (double) v * v;
        }
        return Math.sqrt(sum / (pcm.length / 2));
    }

    @Test void generatedEffectsAreDistinctBoundedAndHaveSilentEdges() {
        var fingerprints = new HashSet<Integer>();
        for (var effect : SoundEffect.values()) {
            byte[] pcm = SoundBank.synthesize(effect);
            assertEquals(0, pcm.length % 2);
            assertTrue(pcm.length > 1000 && pcm.length < 40_000);
            assertTrue(rms(pcm) > 500);
            assertEquals(0, pcm[0]); assertEquals(0, pcm[1]);
            assertEquals(0, pcm[pcm.length - 1]); assertEquals(0, pcm[pcm.length - 2]);
            assertTrue(fingerprints.add(Arrays.hashCode(pcm)));
        }
    }

    @Test void muteAndZeroVolumeDoNotOpenTheDeviceAndVolumeScalesTheActualSignal() throws Exception {
        var output = new Output();
        try (var sounds = new SoundManager(new AudioSettings(false, 70), ignored -> { }, output)) {
            sounds.play(SoundEffect.CORRECT); sounds.awaitIdle(2, TimeUnit.SECONDS);
            assertTrue(output.played.isEmpty());
            sounds.setSettings(new AudioSettings(true, 0)); sounds.play(SoundEffect.CORRECT);
            sounds.awaitIdle(2, TimeUnit.SECONDS); assertTrue(output.played.isEmpty());
            sounds.setSettings(new AudioSettings(true, 100)); sounds.play(SoundEffect.CORRECT); sounds.awaitIdle(2, TimeUnit.SECONDS);
            sounds.setSettings(new AudioSettings(true, 25)); sounds.play(SoundEffect.CORRECT); sounds.awaitIdle(2, TimeUnit.SECONDS);
            assertEquals(2, output.played.size());
            assertEquals(.25, rms(output.played.get(1)) / rms(output.played.get(0)), .001);
        }
        assertTrue(output.closed.await(2, TimeUnit.SECONDS));
    }

    @Test @Timeout(5) void aSlowDeviceDoesNotBlockSwingAndMutingDiscardsQueuedFeedback() throws Exception {
        var entered = new CountDownLatch(1); var release = new CountDownLatch(1); var uiReturned = new CountDownLatch(1);
        var output = new Output() {
            @Override public void play(byte[] pcm) throws Exception {
                assertFalse(SwingUtilities.isEventDispatchThread()); entered.countDown();
                assertTrue(release.await(3, TimeUnit.SECONDS)); super.play(pcm);
            }
        };
        try (var sounds = new SoundManager(AudioSettings.defaults(), ignored -> { }, output)) {
            SwingUtilities.invokeLater(() -> { sounds.play(SoundEffect.DRAW); uiReturned.countDown(); });
            assertTrue(uiReturned.await(1, TimeUnit.SECONDS)); assertTrue(entered.await(1, TimeUnit.SECONDS));
            for (int i = 0; i < 8; i++) sounds.play(SoundEffect.CORRECT);
            sounds.setSettings(new AudioSettings(false, 60)); release.countDown(); sounds.awaitIdle(2, TimeUnit.SECONDS);
            assertEquals(1, output.played.size()); assertTrue(output.stops.get() > 0);
        } finally { release.countDown(); }
    }

    @Test void missingAudioDeviceIsNonfatalAndPreviewCanRetry() throws Exception {
        var attempts = new AtomicInteger();
        var output = new Output() {
            @Override public void play(byte[] pcm) throws Exception {
                if (attempts.incrementAndGet() == 1) throw new LineUnavailableException("No device");
                super.play(pcm);
            }
        };
        try (var sounds = new SoundManager(AudioSettings.defaults(), ignored -> { }, output)) {
            sounds.play(SoundEffect.DRAW); sounds.awaitIdle(2, TimeUnit.SECONDS); assertFalse(sounds.available());
            sounds.play(SoundEffect.CORRECT); sounds.awaitIdle(2, TimeUnit.SECONDS); assertEquals(1, attempts.get());
            sounds.preview(); sounds.awaitIdle(2, TimeUnit.SECONDS);
            assertTrue(sounds.available()); assertEquals(1, output.played.size());
        }
    }

    @Test void closingStopsPendingSoundsAndClosesTheDeviceOnce() throws Exception {
        var output = new Output();
        var saved = new AtomicReference<AudioSettings>();
        var sounds = new SoundManager(AudioSettings.defaults(), saved::set, output);
        sounds.setSettings(new AudioSettings(false, 34)); sounds.persist();
        assertEquals(new AudioSettings(false, 34), saved.get());
        sounds.close(); sounds.close(); sounds.play(SoundEffect.WIN);
        assertTrue(output.closed.await(2, TimeUnit.SECONDS)); assertTrue(output.played.isEmpty());
    }

    @Test void soundPreferencesSurviveReopeningTheStore() throws Exception {
        var node = Preferences.userRoot().node("kr/krookim/davinci/tests/" + UUID.randomUUID());
        try {
            var store = new AudioSettingsStore(node); assertEquals(AudioSettings.defaults(), store.load());
            store.save(new AudioSettings(false, 37));
            assertEquals(new AudioSettings(false, 37), new AudioSettingsStore(node).load());
            node.putInt("volume", 900); assertEquals(100, store.load().volume());
        } finally { node.removeNode(); }
    }
}
