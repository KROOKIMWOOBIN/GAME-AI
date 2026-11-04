package kr.krookim.davinci.ui;

import javax.swing.*;
import java.awt.*;

/** Preserve readable tile sizes; smaller windows can scroll to the next highlighted action. */
final class GameBoardPanel extends JPanel implements Scrollable {
    GameBoardPanel() { super(new GridLayout(5, 1, 0, 9)); setBackground(UiTheme.BG); }
    @Override public Dimension getPreferredSize() { return new Dimension(760, 640); }
    @Override public Dimension getPreferredScrollableViewportSize() { return getPreferredSize(); }
    @Override public int getScrollableUnitIncrement(Rectangle r, int orientation, int direction) { return 24; }
    @Override public int getScrollableBlockIncrement(Rectangle r, int orientation, int direction) { return Math.max(24, r.height - 40); }
    @Override public boolean getScrollableTracksViewportWidth() { return true; }
    @Override public boolean getScrollableTracksViewportHeight() {
        return getParent() instanceof JViewport viewport && viewport.getExtentSize().height >= getPreferredSize().height;
    }
}
