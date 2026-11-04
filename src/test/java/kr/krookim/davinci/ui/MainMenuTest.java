package kr.krookim.davinci.ui;

import kr.krookim.davinci.audio.*;
import kr.krookim.davinci.engine.GameEngine;
import org.junit.jupiter.api.*;
import javax.imageio.ImageIO;
import javax.swing.*;
import java.awt.*;
import java.awt.image.BufferedImage;
import java.nio.file.*;
import java.util.concurrent.*;
import java.util.concurrent.atomic.*;
import static org.junit.jupiter.api.Assertions.*;

@Tag("ui")
class MainMenuTest {
    private GameFrame frame;
    private <T> T edt(Callable<T> task) throws Exception {
        var future = new FutureTask<>(task); SwingUtilities.invokeAndWait(future); return future.get();
    }
    private Component find(Container parent, String name) {
        for (var c : parent.getComponents()) {
            if (name.equals(c.getName())) return c;
            if (c instanceof Container child) { var found = find(child, name); if (found != null) return found; }
        }
        return null;
    }
    private AbstractButton button(Container parent, String name) {
        var b = (AbstractButton) find(parent, name); assertNotNull(b, name); assertTrue(b.isEnabled(), name); return b;
    }
    private void click(Container parent, String name) throws Exception { edt(() -> { button(parent, name).doClick(0); return null; }); }
    private JDialog openSettings(String buttonName) throws Exception {
        edt(() -> { SwingUtilities.invokeLater(() -> button(frame, buttonName).doClick(0)); return null; });
        return edt(() -> {
            for (var w : frame.getOwnedWindows()) if ("settingsDialog".equals(w.getName()) && w.isShowing()) return (JDialog) w;
            throw new AssertionError("Settings window missing");
        });
    }
    private void capture(Container content, String name) throws Exception {
        var bitmap = edt(() -> {
            var image = new BufferedImage(content.getWidth(), content.getHeight(), BufferedImage.TYPE_INT_RGB);
            var graphics = image.createGraphics(); content.printAll(graphics); graphics.dispose(); return image;
        });
        var path = Path.of("docs/screenshots", name); Files.createDirectories(path.getParent()); ImageIO.write(bitmap, "png", path.toFile());
    }
    @AfterEach void close() throws Exception { if (frame != null) edt(() -> { frame.dispose(); return null; }); }

    @Test @Timeout(15) void mainMenuSettingsPreviewPersistenceStartReturnAndExitWork() throws Exception {
        var saved = new AtomicReference<AudioSettings>(); var played = new AtomicInteger();
        var output = new SoundManager.Output() {
            public void play(byte[] pcm) { played.incrementAndGet(); }
            public void stopAll() { }
            public void close() { }
        };
        var sounds = new SoundManager(new AudioSettings(true, 70), saved::set, output);
        frame = edt(() -> { var f = new GameFrame(0, 1000, sounds, true); f.setVisible(true); return f; });
        assertTrue(edt(() -> find(frame, "mainMenu").isShowing()));
        assertFalse(edt(() -> find(frame, "status").isShowing()));
        capture(frame.getContentPane(), "menu.png");
        var dialog = openSettings("menuSettings");
        JDialog initialDialog = dialog;
        click(dialog, "soundEnabled");
        assertFalse(edt(() -> find(initialDialog, "soundVolume").isEnabled()));
        assertFalse(edt(() -> find(initialDialog, "soundPreview").isEnabled()));
        click(dialog, "settingsDone");
        assertEquals(new AudioSettings(false, 70), edt(saved::get));
        dialog = openSettings("menuSettings");
        JDialog currentDialog = dialog;
        assertFalse(edt(() -> ((JCheckBox) find(currentDialog, "soundEnabled")).isSelected()));
        click(dialog, "soundEnabled");
        edt(() -> { ((JSlider) find(currentDialog, "soundVolume")).setValue(30); return null; });
        assertEquals(new AudioSettings(true, 30), sounds.settings());
        sounds.awaitIdle(2, TimeUnit.SECONDS); int beforePreview = played.get();
        click(dialog, "soundPreview"); sounds.awaitIdle(2, TimeUnit.SECONDS); assertTrue(played.get() > beforePreview);
        capture(dialog.getContentPane(), "settings.png");
        click(dialog, "settingsDone"); assertEquals(new AudioSettings(true, 30), edt(saved::get));
        click(frame, "startGame");
        assertFalse(edt(() -> find(frame, "mainMenu").isShowing()));
        assertTrue(edt(() -> find(frame, "status").isShowing()));
        assertNotNull(edt(() -> frame.snapshot()));
        click(frame, "mainMenuButton"); assertTrue(edt(() -> find(frame, "mainMenu").isShowing()));
        click(frame, "exitGame"); assertFalse(edt(() -> frame.isDisplayable()));
    }

    @Test @Timeout(12) void settingsPauseAiAndReturningToMenuCancelsTheOldGame() throws Exception {
        long seed = 0;
        while (true) {
            var v = new GameEngine(seed).viewFor(0);
            if (!v.initialPlacement() && v.current() != 0) break;
            seed++;
        }
        long aiSeed = seed;
        frame = edt(() -> { var f = new GameFrame(aiSeed, 1000); f.setVisible(true); return f; });
        var before = edt(() -> frame.snapshot());
        var dialog = openSettings("gameSettings");
        Thread.sleep(1200);
        assertEquals(before, edt(() -> frame.snapshot()), "AI must pause while changing settings.");
        click(dialog, "settingsDone");
        long deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(3);
        while (before.equals(edt(() -> frame.snapshot())) && System.nanoTime() < deadline) Thread.sleep(30);
        assertNotEquals(before, edt(() -> frame.snapshot()), "AI must resume after closing settings.");
        click(frame, "mainMenuButton");
        Thread.sleep(1200);
        assertTrue(edt(() -> find(frame, "mainMenu").isShowing()));
        assertFalse(edt(() -> find(frame, "status").isShowing()));
    }
}
