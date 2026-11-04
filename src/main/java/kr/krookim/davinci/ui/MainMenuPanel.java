package kr.krookim.davinci.ui;

import javax.swing.*;
import javax.swing.border.EmptyBorder;
import java.awt.*;
import static kr.krookim.davinci.ui.UiTheme.*;

final class MainMenuPanel extends JPanel {
    private final JButton start;
    MainMenuPanel(Runnable onStart, Runnable onSettings, Runnable onExit) {
        super(new GridBagLayout());
        setName("mainMenu"); setBackground(BG);
        var hero = new JPanel(); hero.setOpaque(false); hero.setLayout(new BoxLayout(hero, BoxLayout.Y_AXIS));
        hero.add(label("THE ART OF DEDUCTION", 13, GOLD));
        hero.add(Box.createVerticalStrut(18));
        hero.add(label("DA VINCI", 62, TEXT));
        hero.add(label("CODE", 62, GOLD));
        hero.add(Box.createVerticalStrut(16));
        hero.add(label("다빈치 코드 · 추리 대전", 22, TEXT));
        hero.add(Box.createVerticalStrut(14));
        hero.add(label("흑백 타일에 숨겨진 숫자, 순서 속에 남겨진 단서.", 14, MUTED));
        hero.add(Box.createVerticalStrut(7));
        hero.add(label("세 가지 성향의 AI와 마지막까지 살아남으세요.", 14, MUTED));
        hero.add(Box.createVerticalStrut(30));
        var art = new TileArt(); art.setAlignmentX(Component.LEFT_ALIGNMENT); hero.add(art);
        var controls = panel(new BorderLayout(0, 26));
        controls.setBorder(new EmptyBorder(30, 28, 30, 28));
        controls.add(label("당신의 추리를 시작하세요", 20, TEXT), BorderLayout.NORTH);
        var choices = panel(new GridLayout(3, 1, 0, 13));
        start = button("게임 시작  →", "startGame", onStart);
        start.setBackground(GOLD); start.setForeground(BG); start.setFont(FONT.deriveFont(Font.BOLD, 18f));
        var settings = button("설정", "menuSettings", onSettings);
        var exit = button("종료", "exitGame", onExit);
        for (var b : new JButton[]{start, settings, exit}) { b.setPreferredSize(new Dimension(265, 56)); choices.add(b); }
        controls.add(choices, BorderLayout.CENTER);
        controls.add(label("플레이어 1명 + AI 3명", 13, MUTED), BorderLayout.SOUTH);
        var constraints = new GridBagConstraints();
        constraints.gridx = 0; constraints.gridy = 0; constraints.insets = new Insets(35, 20, 35, 50);
        add(hero, constraints);
        constraints.gridx = 1; constraints.insets = new Insets(35, 0, 35, 20); add(controls, constraints);
        constraints.gridx = 0; constraints.gridy = 1; constraints.gridwidth = 2; constraints.insets = new Insets(20, 0, 10, 0);
        add(label("0–11  ·  흑백 타일  ·  조커     /     인터넷 연결 없이 플레이", 13, MUTED), constraints);
    }
    JButton startButton() { return start; }

    private static final class TileArt extends JComponent {
        TileArt() { setPreferredSize(new Dimension(370, 115)); setMaximumSize(new Dimension(370, 115)); }
        @Override protected void paintComponent(Graphics graphics) {
            var g = (Graphics2D) graphics.create();
            g.setRenderingHint(RenderingHints.KEY_ANTIALIASING, RenderingHints.VALUE_ANTIALIAS_ON);
            String[] values = {"3", "7", "?", "조커"};
            for (int i = 0; i < values.length; i++) {
                int x = i * 82, y = i % 2 == 0 ? 2 : 9;
                g.setColor(i % 2 == 0 ? new Color(11, 16, 23) : new Color(233, 230, 220));
                g.fillRoundRect(x, y, 69, 92, 12, 12); g.setColor(GOLD); g.drawRoundRect(x, y, 69, 92, 12, 12);
                g.setColor(i % 2 == 0 ? TEXT : BG); g.setFont(FONT.deriveFont(Font.BOLD, i == 3 ? 20f : 32f));
                g.drawString(values[i], x + (69 - g.getFontMetrics().stringWidth(values[i])) / 2, y + 54);
            }
            g.dispose();
        }
    }
}
