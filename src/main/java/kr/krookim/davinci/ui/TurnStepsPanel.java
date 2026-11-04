package kr.krookim.davinci.ui;

import kr.krookim.davinci.engine.PlayerView;
import javax.swing.*;
import javax.swing.border.*;
import java.awt.*;
import static kr.krookim.davinci.ui.UiTheme.*;

final class TurnStepsPanel extends JPanel {
    TurnStepsPanel() {
        super(new GridLayout(1, 6, 6, 0));
        setBackground(PANEL); setPreferredSize(new Dimension(0, 29)); setName("turnSteps");
    }

    void update(TurnGuide guide, PlayerView view) {
        removeAll();
        if (view.initialPlacement() || guide.step() == 0) {
            setLayout(new GridLayout(1, 1));
            add(label(view.initialPlacement() ? "준비: 조커를 배치하면 경기가 시작됩니다."
                    : guide.is(TurnGuide.Stage.FINISHED) ? "경기가 끝났습니다. 결과를 확인하세요."
                    : "AI가 자동으로 진행합니다. 내 차례까지 기다려 주세요.", 12, MUTED));
        } else {
            setLayout(new GridLayout(1, 6, 6, 0));
            String[] steps = {"1  뽑기", "2  상대 타일", "3  숫자 선택", "4  추측하기", "5  계속 / 멈추기",
                    guide.is(TurnGuide.Stage.PENALTY) ? "6  내 타일 공개" : "6  내 패에 놓기"};
            for (int i = 0; i < steps.length; i++) {
                boolean current = guide.step() == i + 1;
                var item = label(steps[i], 12, current ? BG : MUTED);
                item.setHorizontalAlignment(SwingConstants.CENTER); item.setOpaque(true);
                item.setBackground(current ? GUIDE_YELLOW : LINE);
                item.setBorder(new EmptyBorder(4, 4, 4, 4));
                if (i + 1 < guide.step()) item.setForeground(TEXT);
                if (view.held() == null && view.blackRemaining() + view.whiteRemaining() == 0) {
                    if (i == 0) { item.setText("1  뽑기 생략"); item.setForeground(MUTED); }
                    if (i == 5 && !guide.is(TurnGuide.Stage.PENALTY)) item.setText("6  오답 시 공개");
                }
                add(item);
            }
        }
        revalidate(); repaint();
    }
}
