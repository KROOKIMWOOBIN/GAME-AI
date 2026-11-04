package kr.krookim.davinci.ui;

import kr.krookim.davinci.ai.*;
import kr.krookim.davinci.audio.*;
import kr.krookim.davinci.engine.*;
import org.junit.jupiter.api.*;
import javax.imageio.ImageIO;
import javax.swing.*;
import java.awt.*;
import java.awt.image.BufferedImage;
import java.nio.file.*;
import java.util.Random;
import java.util.concurrent.*;
import static org.junit.jupiter.api.Assertions.*;

@Tag("ui")
class GameFrameTest {
    private GameFrame frame;

    private <T> T edt(Callable<T> callable) throws Exception {
        var task = new FutureTask<>(callable);
        SwingUtilities.invokeAndWait(task);
        return task.get();
    }

    private Component find(Container container, String name) {
        for (Component c : container.getComponents()) {
            if (name.equals(c.getName())) return c;
            if (c instanceof Container child) { Component found = find(child, name); if (found != null) return found; }
        }
        return null;
    }

    private JButton button(String name) {
        var c = find(frame, name);
        assertNotNull(c, "Missing button: " + name);
        assertInstanceOf(JButton.class, c);
        assertTrue(c.isEnabled(), "Disabled button: " + name);
        return (JButton) c;
    }

    private void click(String name) throws Exception {
        edt(() -> { button(name).doClick(0); return null; });
    }

    private void capture(String filename) throws Exception {
        var screenshot = edt(() -> {
            var content = frame.getContentPane();
            var bitmap = new BufferedImage(content.getWidth(), content.getHeight(), BufferedImage.TYPE_INT_RGB);
            var graphics = bitmap.createGraphics();
            content.printAll(graphics);
            graphics.dispose();
            return bitmap;
        });
        Path out = Path.of("docs/screenshots", filename);
        Files.createDirectories(out.getParent());
        ImageIO.write(screenshot, "png", out.toFile());
    }

    @AfterEach void close() throws Exception {
        if (frame != null) edt(() -> { frame.dispose(); return null; });
    }

    @Test @Timeout(55)
    void realWindowSupportsInitialJokerRulesTwoCompleteGamesAndRestart() throws Exception {
        assertFalse(GraphicsEnvironment.isHeadless(), "UI tests require a desktop session.");
        long seed = 0;
        while (true) {
            var v = new GameEngine(seed).viewFor(0);
            if (v.initialPlacement() && v.current() == 0) break;
            seed++;
        }
        long firstSeed = seed;
        var heard = ConcurrentHashMap.<Integer>newKeySet();
        var sounds = new SoundManager(AudioSettings.defaults(), ignored -> { }, new SoundManager.Output() {
            public void play(byte[] pcm) { heard.add(java.util.Arrays.hashCode(pcm)); }
            public void stopAll() { }
            public void close() { }
        });
        frame = edt(() -> { var f = new GameFrame(firstSeed, 0, sounds, false); f.setVisible(true); return f; });
        assertTrue(edt(() -> frame.snapshot().initialPlacement()));
        long firstJoker = edt(() -> frame.snapshot().held().id());
        capture("initial.png");
        // Dispatch button events directly so another desktop window cannot steal a test click.
        click("place-" + edt(() -> frame.snapshot().legalPositions().getFirst()));
        assertTrue(edt(() -> frame.snapshot().held() == null || frame.snapshot().held().id() != firstJoker));
        click("rules");
        assertTrue(edt(() -> {
            for (var window : frame.getOwnedWindows()) if ("rulesDialog".equals(window.getName()) && window.isVisible()) {
                window.dispose(); return true;
            }
            return false;
        }));
        edt(() -> { ((JComboBox<?>) find(frame, "aiSpeed")).setSelectedIndex(2); return null; });
        boolean screenshot = false;
        for (int game = 0; game < 2; game++) {
            if (game == 1) edt(() -> { frame.restart(0); return null; });
            AiStrategy human = game == 0 ? new DeductionAi(Personality.BALANCED) : new RandomAi();
            var random = new Random(100 + game);
            long deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(23);
            while (true) {
                assertTrue(System.nanoTime() < deadline, "UI game timed out");
                PlayerView v = edt(() -> frame.snapshot());
                if (v.phase() == Phase.FINISHED) {
                    assertNotNull(v.winner());
                    assertNotNull(edt(() -> find(frame, "playAgain")));
                    if (game == 0) capture("result.png");
                    break;
                }
                if (v.current() != 0) { Thread.sleep(15); continue; }
                switch (v.phase()) {
                    case DRAW -> click("draw-" + human.chooseDraw(v, random).name());
                    case PLACE -> click("place-" + human.choosePlacement(v, random));
                    case PENALTY -> click("tile-" + human.choosePenalty(v, random));
                    case DECIDE -> click(human.shouldContinue(v) ? "continue" : "stop");
                    case GUESS -> {
                        var guess = human.chooseGuess(v, random);
                        assertFalse(edt(() -> ((JButton) find(frame, "stop")).isEnabled()));
                        click("tile-" + guess.tileId()); click("value-" + guess.value());
                        if (!screenshot) { capture("game.png"); screenshot = true; }
                        click("guess");
                    }
                    case FINISHED -> fail("Unexpected phase");
                }
            }
        }
        assertTrue(screenshot);
        sounds.awaitIdle(2, TimeUnit.SECONDS);
        for (var effect : new SoundEffect[]{SoundEffect.START, SoundEffect.DRAW, SoundEffect.PLACE, SoundEffect.CORRECT, SoundEffect.INCORRECT})
            assertTrue(heard.contains(java.util.Arrays.hashCode(SoundBank.withVolume(SoundBank.synthesize(effect), 60))), "Missing feedback: " + effect);
        assertTrue(heard.contains(java.util.Arrays.hashCode(SoundBank.withVolume(SoundBank.synthesize(SoundEffect.WIN), 60)))
                || heard.contains(java.util.Arrays.hashCode(SoundBank.withVolume(SoundBank.synthesize(SoundEffect.LOSE), 60))));
        click("playAgain");
        assertNull(edt(() -> frame.snapshot().winner()));
        assertTrue(edt(() -> frame.isDisplayable()));
    }

    @Test @Timeout(10)
    void restartingWhileAnAiTimerIsPendingDiscardsThePreviousGame() throws Exception {
        long seed = 0;
        while (true) {
            var v = new GameEngine(seed).viewFor(0);
            if (!v.initialPlacement() && v.current() != 0) break;
            seed++;
        }
        long aiSeed = seed;
        frame = edt(() -> { var f = new GameFrame(aiSeed, 1000); f.setVisible(true); return f; });
        long humanSeed = 0;
        while (new GameEngine(humanSeed).viewFor(0).current() != 0) humanSeed++;
        long resetSeed = humanSeed;
        PlayerView after = edt(() -> { frame.restart(resetSeed); return frame.snapshot(); });
        Thread.sleep(1200);
        assertEquals(after, edt(() -> frame.snapshot()), "Old AI action must not mutate the new game.");
        click("newGame");
        assertNull(edt(() -> frame.snapshot().winner()));
    }
}
