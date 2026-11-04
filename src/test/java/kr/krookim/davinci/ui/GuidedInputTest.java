package kr.krookim.davinci.ui;

import kr.krookim.davinci.engine.*;
import org.junit.jupiter.api.*;
import javax.imageio.ImageIO;
import javax.swing.*;
import java.awt.*;
import java.awt.image.BufferedImage;
import java.nio.file.*;
import java.util.concurrent.*;
import static org.junit.jupiter.api.Assertions.*;

@Tag("ui")
class GuidedInputTest {
    private GameFrame frame;
    private <T> T edt(Callable<T> action) throws Exception {
        var task = new FutureTask<>(action); SwingUtilities.invokeAndWait(task); return task.get();
    }
    private JComponent find(Container parent, String name) {
        for (var c : parent.getComponents()) {
            if (name.equals(c.getName())) return (JComponent) c;
            if (c instanceof Container container) { var found = find(container, name); if (found != null) return found; }
        }
        return null;
    }
    private JComponent component(String name) { var c = find(frame, name); assertNotNull(c, name); return c; }
    private void click(String name) throws Exception {
        edt(() -> { var b = (AbstractButton) component(name); assertTrue(b.isEnabled(), name); b.doClick(0); return null; });
    }
    private void yellow(String name, boolean expected) throws Exception {
        assertEquals(expected, edt(() -> Boolean.TRUE.equals(component(name).getClientProperty("nextAction"))), name);
    }
    private void step(int number) throws Exception {
        assertTrue(edt(() -> ((JLabel) component("guideTitle")).getText().startsWith(number + " ·")));
    }
    private void visibleInBoard(String name) throws Exception {
        assertTrue(edt(() -> {
            var c = component(name); var scroll = (JScrollPane) component("gameBoardScroll");
            var rectangle = SwingUtilities.convertRectangle(c, new Rectangle(0, 0, c.getWidth(), c.getHeight()), scroll.getViewport().getView());
            return scroll.getViewport().getViewRect().contains(rectangle);
        }), "Next action must be fully visible: " + name);
    }
    private void capture(String name) throws Exception {
        var bitmap = edt(() -> {
            var root = frame.getContentPane();
            var image = new BufferedImage(root.getWidth(), root.getHeight(), BufferedImage.TYPE_INT_RGB);
            var graphics = image.createGraphics(); root.printAll(graphics); graphics.dispose(); return image;
        });
        var path = Path.of("docs/screenshots", name); Files.createDirectories(path.getParent()); ImageIO.write(bitmap, "png", path.toFile());
    }
    @AfterEach void close() throws Exception { if (frame != null) edt(() -> { frame.dispose(); return null; }); }

    @Test @Timeout(15) void yellowGuideFollowsTheWholeInputSequenceAndRetargetingClearsTheValue() throws Exception {
        long seed = 0;
        while (true) {
            var v = new GameEngine(seed).viewFor(0);
            if (!v.initialPlacement() && v.current() == 0) break;
            seed++;
        }
        long gameSeed = seed;
        var oracle = new GameEngine(seed);
        frame = edt(() -> { var f = new GameFrame(gameSeed, 10_000); f.setSize(1060, 760); f.setVisible(true); return f; });
        step(1);
        var v = edt(() -> frame.snapshot());
        var color = v.blackRemaining() > 0 ? TileColor.BLACK : TileColor.WHITE;
        String draw = "draw-" + color.name(); yellow(draw, true); visibleInBoard(draw);
        assertFalse(edt(() -> component("guessValues").isShowing()));
        capture("guide-draw.png");
        oracle.draw(color); click(draw); step(2);
        long first = v.players().get(1).tiles().getFirst().id();
        long second = v.players().get(2).tiles().getFirst().id();
        yellow("tile-" + first, true); visibleInBoard("tile-" + first);
        assertFalse(edt(() -> component("value-0").isEnabled()));
        assertFalse(edt(() -> component("guess").isEnabled()));
        capture("guide-target.png");
        click("tile-" + first); step(3); yellow("guessValues", true); yellow("tile-" + first, false);
        assertFalse(edt(() -> Boolean.TRUE.equals(component("value-0").getClientProperty("selectedChoice"))));
        capture("guide-value.png");
        click("value-0"); step(4); yellow("guess", true); yellow("guessValues", false);
        assertTrue(edt(() -> ((JTextArea) component("selectionSummary")).getText().contains("추측할 값: 0")));
        click("tile-" + second); step(3); yellow("guessValues", true);
        assertFalse(edt(() -> component("guess").isEnabled()));
        assertFalse(edt(() -> Boolean.TRUE.equals(component("value-0").getClientProperty("selectedChoice"))));
        int secondValue = oracle.viewFor(2).players().get(2).tiles().getFirst().value();
        click("value-" + secondValue); click("guess"); step(5);
        yellow("continue", true); yellow("stop", true);
        assertFalse(edt(() -> component("guessValues").isShowing()));
        click("continue"); step(2); assertFalse(edt(() -> component("value-0").isEnabled()));
        int firstValue = oracle.viewFor(1).players().get(1).tiles().getFirst().value();
        click("tile-" + first); click("value-" + firstValue); click("guess"); click("stop"); step(6);
        int position = edt(() -> frame.snapshot().legalPositions().getFirst());
        yellow("place-" + position, true); visibleInBoard("place-" + position);
        capture("guide-placement.png");
        click("place-" + position);
        assertTrue(edt(() -> ((JLabel) component("guideTitle")).getText().contains("AI")));
        yellow(draw, false);
    }
}
