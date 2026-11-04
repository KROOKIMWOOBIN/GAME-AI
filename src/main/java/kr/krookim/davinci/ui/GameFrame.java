package kr.krookim.davinci.ui;

import kr.krookim.davinci.ai.*;
import kr.krookim.davinci.audio.*;
import kr.krookim.davinci.engine.*;
import javax.swing.*;
import javax.swing.border.*;
import java.awt.*;
import java.awt.event.*;
import java.util.*;
import java.util.concurrent.CancellationException;
import static kr.krookim.davinci.ui.UiTheme.*;

public final class GameFrame extends JFrame {
    private static final String RULES = "다빈치 코드 · 게임 규칙\n\n"
            + "검정·흰색 각각 0~11과 조커, 총 26개를 사용합니다. 네 명은 3개씩 받고 무작위 선공으로 시작합니다.\n\n"
            + "숫자는 왼쪽부터 오름차순, 같은 숫자는 검정이 먼저입니다. 조커는 원하는 틈에 놓고 이후 옮길 수 없습니다. "
            + "새 숫자를 넣을 위치가 여러 곳이면 표시된 위치 중 하나를 고릅니다.\n\n"
            + "① 중앙에서 타일 색을 골라 하나 뽑습니다. 뽑은 타일은 차례가 끝날 때까지 옆에 보관합니다.\n"
            + "② 상대의 비공개 타일을 누르고 숫자 또는 조커를 선택한 뒤 추측합니다. 첫 추측은 필수입니다.\n"
            + "③ 정답이면 상대 타일이 공개됩니다. 계속 추측하거나 멈출 수 있습니다.\n"
            + "④ 멈추면 보관 타일을 비공개로 삽입합니다. 오답이면 보관 타일을 공개하여 삽입하고 차례가 끝납니다.\n\n"
            + "중앙이 비면 뽑기 없이 추측합니다. 이때 오답이면 내 비공개 타일 하나를 선택해 공개합니다.\n\n"
            + "모든 패가 공개되면 탈락합니다. 마지막 생존자가 승리합니다. 내가 탈락하면 AI 경기를 관전합니다.\n\n"
            + "공격형: 다음 대상의 후보 4개 이하일 때 계속\n균형형: 2개 이하일 때 계속\n신중형: 1개일 때만 계속\n"
            + "AI는 자기 패와 공개 정보만 사용하며, 서로 비공개 패를 공유하지 않습니다.\n\n"
            + "조작: 타일 클릭 → 값 선택 → 추측하기 / Ctrl+N 새 게임 / F1 규칙\n\n"
            + "규칙 출처: Winning Moves, Da Vinci Code 공식 규칙서\n"
            + "https://winningmoves.de/media/d3/6a/d6/1625743254/Da_Vinci_Code.pdf";
    private GameEngine engine;
    private final AiStrategy[] strategies = { null, new DeductionAi(Personality.AGGRESSIVE),
            new DeductionAi(Personality.BALANCED), new DeductionAi(Personality.CAUTIOUS) };
    private Random[] randoms;
    private final GameBoardPanel board = new GameBoardPanel();
    private final JScrollPane boardScroll = new JScrollPane(board, ScrollPaneConstants.VERTICAL_SCROLLBAR_AS_NEEDED, ScrollPaneConstants.HORIZONTAL_SCROLLBAR_NEVER);
    private final TurnStepsPanel steps = new TurnStepsPanel();
    private final JPanel actions = panel(new BorderLayout(0, 12));
    private final JLabel status = label("", 16, TEXT);
    private final JTextArea logArea = new JTextArea();
    private Long selected;
    private Integer selectedValue;
    private TurnGuide guide;
    private long generation;
    private boolean busy;
    private javax.swing.Timer timer;
    private SwingWorker<AiAction, Void> worker;
    private int aiDelay = 550;
    private JDialog rulesDialog;
    private SettingsDialog settingsDialog;
    private final SoundManager sounds;
    private final CardLayout screens = new CardLayout();
    private final JPanel root = new JPanel(screens);
    private final JPanel gamePanel = new JPanel(new BorderLayout(18, 14));
    private final MainMenuPanel mainMenu;
    private boolean gameActive;
    private boolean settingsOpen;

    public GameFrame() { this(System.nanoTime(), 550, SoundManager.forUser(), true); }

    GameFrame(long seed, int delay) {
        this(seed, delay, SoundManager.silent(), false);
    }

    GameFrame(long seed, int delay, SoundManager sounds, boolean startOnMenu) {
        super("다빈치 코드 · 추리 대전");
        this.sounds = sounds;
        aiDelay = delay;
        setDefaultCloseOperation(WindowConstants.DISPOSE_ON_CLOSE);
        setSize(1280, 900);
        setMinimumSize(new Dimension(1060, 760));
        setLocationRelativeTo(null);
        setContentPane(root);
        gamePanel.setBackground(BG);
        gamePanel.setBorder(new EmptyBorder(20, 24, 20, 24));
        gamePanel.add(header(), BorderLayout.NORTH);
        boardScroll.setBorder(null);
        boardScroll.getViewport().setBackground(BG);
        boardScroll.setName("gameBoardScroll");
        gamePanel.add(boardScroll, BorderLayout.CENTER);
        gamePanel.add(sidebar(), BorderLayout.EAST);
        mainMenu = new MainMenuPanel(() -> restart(System.nanoTime()), this::showSettings, this::dispose);
        root.add(mainMenu, "menu"); root.add(gamePanel, "game");
        getRootPane().getInputMap(JComponent.WHEN_IN_FOCUSED_WINDOW).put(KeyStroke.getKeyStroke("control N"), "new");
        getRootPane().getActionMap().put("new", new AbstractAction() {
            @Override public void actionPerformed(ActionEvent e) { restart(System.nanoTime()); }
        });
        getRootPane().getInputMap(JComponent.WHEN_IN_FOCUSED_WINDOW).put(KeyStroke.getKeyStroke("F1"), "rules");
        getRootPane().getActionMap().put("rules", new AbstractAction() {
            @Override public void actionPerformed(ActionEvent e) { showRules(); }
        });
        addWindowListener(new WindowAdapter() {
            @Override public void windowOpened(WindowEvent e) { scheduleAi(); }
            @Override public void windowClosed(WindowEvent e) {
                cancelAi();
                if (rulesDialog != null) rulesDialog.dispose();
                if (settingsDialog != null) settingsDialog.dispose();
                sounds.persist();
                sounds.close();
            }
        });
        if (startOnMenu) showMainMenu(); else restart(seed);
    }

    private JPanel header() {
        var box = panel(new BorderLayout(12, 8));
        var title = panel(new GridLayout(2, 1, 0, 3));
        title.add(label("DA VINCI CODE", 28, GOLD));
        title.add(label("다빈치 코드  /  세 가지 성향과 한 번의 추리", 13, MUTED));
        box.add(title, BorderLayout.WEST);
        var tools = panel(new FlowLayout(FlowLayout.RIGHT, 9, 0));
        tools.add(label("AI 속도", 12, MUTED));
        var speed = new JComboBox<>(new String[]{"일반", "빠르게", "즉시"});
        speed.setName("aiSpeed");
        speed.setFont(FONT);
        speed.addActionListener(e -> aiDelay = new int[]{550, 160, 0}[speed.getSelectedIndex()]);
        tools.add(speed);
        tools.add(button("새 게임", "newGame", () -> restart(System.nanoTime())));
        tools.add(button("규칙 안내", "rules", this::showRules));
        tools.add(button("설정", "gameSettings", this::showSettings));
        tools.add(button("메인 화면", "mainMenuButton", this::showMainMenu));
        box.add(tools, BorderLayout.EAST);
        status.setBorder(new CompoundBorder(new MatteBorder(1, 0, 0, 0, LINE), new EmptyBorder(7, 0, 0, 0)));
        status.setName("status");
        var progress = panel(new BorderLayout(0, 7));
        progress.add(status, BorderLayout.NORTH); progress.add(steps, BorderLayout.SOUTH);
        box.add(progress, BorderLayout.SOUTH);
        return box;
    }

    private JPanel sidebar() {
        var side = panel(new BorderLayout(0, 14));
        side.setPreferredSize(new Dimension(324, 650));
        actions.setBorder(cardBorder());
        actions.setPreferredSize(new Dimension(324, 425));
        side.add(actions, BorderLayout.NORTH);
        var historyPanel = panel(new BorderLayout(0, 12));
        historyPanel.setBorder(cardBorder());
        historyPanel.add(label("공개 기록", 15, GOLD), BorderLayout.NORTH);
        logArea.setName("publicLog");
        logArea.setEditable(false);
        logArea.setLineWrap(true);
        logArea.setWrapStyleWord(true);
        logArea.setFont(FONT.deriveFont(12f));
        logArea.setForeground(TEXT);
        logArea.setBackground(PANEL);
        logArea.setMargin(new Insets(0, 0, 4, 8));
        var scroll = new JScrollPane(logArea);
        scroll.setBorder(null);
        historyPanel.add(scroll, BorderLayout.CENTER);
        side.add(historyPanel, BorderLayout.CENTER);
        return side;
    }

    void restart(long seed) {
        cancelAi();
        sounds.stopAll();
        gameActive = true;
        screens.show(root, "game");
        getRootPane().setDefaultButton(null);
        selected = null;
        selectedValue = null;
        guide = null;
        engine = new GameEngine(seed);
        randoms = new Random[4];
        for (int p = 0; p < 4; p++) randoms[p] = new Random(seed ^ (0x9E3779B97F4A7C15L * (p + 1)));
        sounds.play(SoundEffect.START);
        render();
    }

    private void cancelAi() {
        generation++;
        if (timer != null) timer.stop();
        if (worker != null) worker.cancel(true);
        busy = false;
    }

    private void showMainMenu() {
        cancelAi();
        sounds.stopAll();
        gameActive = false;
        engine = null;
        selected = null;
        selectedValue = null;
        guide = null;
        if (rulesDialog != null) rulesDialog.dispose();
        screens.show(root, "menu");
        getRootPane().setDefaultButton(mainMenu.startButton());
    }

    private void showSettings() {
        sounds.play(SoundEffect.CLICK);
        settingsOpen = true;
        cancelAi();
        settingsDialog = new SettingsDialog(this, sounds);
        try { settingsDialog.setVisible(true); }
        finally {
            settingsOpen = false;
            settingsDialog = null;
            if (gameActive && isDisplayable()) render();
        }
    }

    PlayerView snapshot() { return engine.viewFor(0); }

    private void render() {
        // AI initial arrangement is private and trivial (a random legal gap). Complete it before
        // showing any opponent rows so the setup animation cannot identify their hidden jokers.
        while (true) {
            int owner = engine.viewFor(0).current();
            var setup = engine.viewFor(owner);
            if (!setup.initialPlacement() || owner == 0) break;
            engine.place(strategies[owner].choosePlacement(setup, randoms[owner]));
        }
        var view = snapshot();
        boolean human = view.myTurn();
        var previousStage = guide == null ? null : guide.stage();
        guide = TurnGuide.from(view, selected, selectedValue);
        steps.update(guide, view);
        String turnLabel = view.phase() == Phase.FINISHED ? "경기 종료 · " + view.players().get(view.winner()).name() + " 승리"
                : view.initialPlacement() ? "준비 · " + view.players().get(view.current()).name() + " 조커 배치"
                : view.turn() + "번째 차례 · " + view.players().get(view.current()).name();
        status.setText(turnLabel + (view.players().getFirst().eliminated() && view.phase() != Phase.FINISHED ? "  /  탈락 · AI 경기 관전 중" : human ? "  /  노란 테두리 = 지금 할 행동" : ""));
        board.removeAll();
        for (int p = 1; p < 4; p++) board.add(playerRow(view, p));
        board.add(center(view));
        board.add(playerRow(view, 0));
        actions.removeAll();
        actions.setPreferredSize(new Dimension(324, view.phase() == Phase.GUESS ? 425
                : view.phase() == Phase.FINISHED ? 340 : view.phase() == Phase.DECIDE ? 235 : 210));
        if (view.phase() == Phase.FINISHED) result(view);
        else {
            var guideTitle = label(guide.title(), 17, human ? GUIDE_YELLOW : MUTED);
            guideTitle.setName("guideTitle");
            actions.add(guideTitle, BorderLayout.NORTH);
            var content = panel(new BorderLayout(0, 10));
            var instruction = wrapped(guide.instruction()); instruction.setRows(4); instruction.setName("guideInstruction");
            content.add(instruction, BorderLayout.NORTH);
            var values = panel(new GridLayout(4, 4, 5, 5));
            values.setName("guessValues");
            values.setVisible(view.phase() == Phase.GUESS);
            nextAction(values, guide.is(TurnGuide.Stage.VALUE));
            for (int n = 0; n <= 12; n++) {
                int value = n == 12 ? PlayerView.JOKER : n;
                var b = button(PlayerView.valueLabel(value), "value-" + value, () -> { selectedValue = value; sounds.play(SoundEffect.CLICK); render(); });
                b.setEnabled(human && view.phase() == Phase.GUESS && selected != null);
                b.putClientProperty("selectedChoice", Objects.equals(selectedValue, value));
                if (Objects.equals(selectedValue, value)) { b.setBackground(SELECTED); b.setForeground(BG); }
                values.add(b);
            }
            content.add(values, BorderLayout.CENTER);
            var choice = panel(new BorderLayout(0, 7));
            choice.setVisible(view.phase() == Phase.GUESS);
            String targetText = selected == null ? "상대 타일을 먼저 선택하세요." : targetLabel(view, selected);
            var selection = wrapped(targetText + "\n추측할 값: " + (selectedValue == null ? "아직 선택하지 않음" : PlayerView.valueLabel(selectedValue)));
            selection.setName("selectionSummary"); selection.setFont(FONT.deriveFont(12f));
            choice.add(selection, BorderLayout.NORTH);
            var guess = button("추측하기  →", "guess", () -> act(() -> engine.guess(selected, selectedValue)));
            guess.setEnabled(guide.is(TurnGuide.Stage.CONFIRM));
            nextAction(guess, guide.is(TurnGuide.Stage.CONFIRM));
            guess.setPreferredSize(new Dimension(0, 36));
            choice.add(guess, BorderLayout.SOUTH);
            content.add(choice, BorderLayout.SOUTH);
            actions.add(content, BorderLayout.CENTER);
            var options = panel(new GridLayout(1, 2, 8, 0));
            options.setVisible(view.phase() == Phase.DECIDE);
            var more = button("계속 추측", "continue", () -> act(engine::continueGuessing));
            var stop = button("멈추기", "stop", () -> act(engine::stop));
            more.setEnabled(human && view.phase() == Phase.DECIDE);
            stop.setEnabled(human && view.phase() == Phase.DECIDE);
            nextAction(more, guide.is(TurnGuide.Stage.DECIDE)); nextAction(stop, guide.is(TurnGuide.Stage.DECIDE));
            options.add(more); options.add(stop);
            actions.add(options, BorderLayout.SOUTH);
        }
        String text = String.join("\n\n", view.log());
        if (!text.equals(logArea.getText())) { logArea.setText(text); logArea.setCaretPosition(logArea.getDocument().getLength()); }
        board.revalidate(); board.repaint(); actions.revalidate(); actions.repaint();
        if (previousStage != guide.stage()) focusNextAction();
        scheduleAi();
    }

    private JPanel playerRow(PlayerView view, int index) {
        var player = view.players().get(index);
        var row = panel(new BorderLayout(0, 8));
        row.setBorder(new CompoundBorder(new LineBorder(view.current() == index && view.phase() != Phase.FINISHED ? GOLD : LINE, 1, true),
                new EmptyBorder(9, 13, 6, 13)));
        String personality = index == 1 ? "후보 4개 이하에서 계속" : index == 2 ? "후보 2개 이하에서 계속" : index == 3 ? "확정된 값에서만 계속" : "내 숫자는 나에게만 보입니다";
        row.add(label(player.name() + "   ·   " + (player.eliminated() ? "탈락" : "비공개 " + player.hiddenCount() + "개")
                + "   /   " + personality, 12, player.eliminated() ? MUTED : TEXT), BorderLayout.NORTH);
        var tiles = panel(new FlowLayout(FlowLayout.LEFT, 7, 0));
        if (view.initialPlacement() && index != 0) {
            tiles.add(label("초기 패 준비 중 · 배치가 끝나면 3개 타일을 표시합니다.", 13, MUTED));
            row.add(tiles, BorderLayout.CENTER);
            return row;
        }
        boolean placing = index == 0 && view.myTurn() && view.phase() == Phase.PLACE;
        for (int i = 0; i <= player.tiles().size(); i++) {
            if (placing && view.legalPositions().contains(i)) {
                int position = i;
                var slot = button("여기", "place-" + i, () -> act(() -> engine.place(position)));
                slot.setPreferredSize(new Dimension(52, 70));
                slot.setForeground(GUIDE_YELLOW);
                nextAction(slot, true);
                slot.setToolTipText((i + 1) + "번 위치에 삽입");
                tiles.add(slot);
            }
            if (i == player.tiles().size()) break;
            var tile = player.tiles().get(i);
            boolean selectable = view.myTurn() && ((index != 0 && view.phase() == Phase.GUESS && !tile.revealed())
                    || (index == 0 && view.phase() == Phase.PENALTY && !tile.revealed()));
            boolean highlight = selectable && (guide.is(TurnGuide.Stage.TARGET) || guide.is(TurnGuide.Stage.PENALTY));
            var b = new TileButton(tile, Objects.equals(selected, tile.id()), selectable, highlight);
            b.setName("tile-" + tile.id());
            b.addActionListener(e -> {
                if (!selectable) return;
                if (view.phase() == Phase.PENALTY) act(() -> engine.revealPenalty(tile.id()));
                else {
                    if (!Objects.equals(selected, tile.id())) selectedValue = null;
                    selected = tile.id(); sounds.play(SoundEffect.CLICK); render();
                }
            });
            tiles.add(b);
        }
        var scroll = new JScrollPane(tiles, ScrollPaneConstants.VERTICAL_SCROLLBAR_NEVER, ScrollPaneConstants.HORIZONTAL_SCROLLBAR_AS_NEEDED);
        scroll.setBorder(null);
        scroll.getViewport().setBackground(PANEL);
        row.add(scroll, BorderLayout.CENTER);
        return row;
    }

    private JPanel center(PlayerView view) {
        var center = panel(new BorderLayout(10, 7));
        center.setBorder(cardBorder());
        center.add(label("중앙 타일   ·   " + (view.blackRemaining() + view.whiteRemaining()) + "개 남음", 15, GOLD), BorderLayout.NORTH);
        var drawButtons = panel(new FlowLayout(FlowLayout.LEFT, 10, 0));
        for (var color : TileColor.values()) {
            var b = button(color.label() + " 뽑기  " + view.remaining(color), "draw-" + color.name(), () -> act(() -> engine.draw(color)));
            b.setEnabled(view.myTurn() && view.phase() == Phase.DRAW && view.remaining(color) > 0);
            nextAction(b, b.isEnabled());
            b.setPreferredSize(new Dimension(138, 40));
            drawButtons.add(b);
        }
        center.add(drawButtons, BorderLayout.CENTER);
        String heldText = view.held() == null ? "보관 타일 없음  ·  첫 추측은 반드시 해야 합니다."
                : view.current() == 0 ? "내 보관 타일  ·  " + view.held().color().label() + " " + view.held().label()
                        + (view.placementRevealed() ? "  /  공개 상태로 삽입" : "  /  비공개")
                : "상대 보관 타일  ·  " + view.held().color().label() + (view.held().revealed() ? " " + view.held().label() + " 공개" : " 비공개");
        center.add(label(heldText, 12, MUTED), BorderLayout.SOUTH);
        return center;
    }

    private void result(PlayerView view) {
        actions.add(label(view.players().get(view.winner()).name() + " 승리!", 24, GOLD), BorderLayout.NORTH);
        var stats = panel(new GridLayout(6, 1, 0, 8));
        stats.add(label("정답 / 추측 횟수", 13, MUTED));
        for (var p : view.players()) {
            long guesses = view.history().stream().filter(g -> g.actor() == p.index()).count();
            long hits = view.history().stream().filter(g -> g.actor() == p.index() && g.correct()).count();
            stats.add(label(p.name() + "    " + hits + " / " + guesses, 14, TEXT));
        }
        stats.add(label("총 " + view.turn() + "차례 · 마지막 생존자 승리", 12, MUTED));
        actions.add(stats, BorderLayout.CENTER);
        var again = button("새로운 추리 시작", "playAgain", () -> restart(System.nanoTime()));
        nextAction(again, true);
        actions.add(again, BorderLayout.SOUTH);
    }

    private String targetLabel(PlayerView view, long id) {
        for (var p : view.players()) for (int i = 0; i < p.tiles().size(); i++)
            if (p.tiles().get(i).id() == id) return p.name() + " · " + (i + 1) + "번 " + p.tiles().get(i).color().label();
        return "상대 타일을 먼저 선택하세요.";
    }

    private void act(Runnable action) {
        try {
            applyActionWithSound(action);
            selected = null;
            selectedValue = null;
            render();
        } catch (IllegalArgumentException | IllegalStateException ex) {
            JOptionPane.showMessageDialog(this, ex.getMessage(), "행동 안내", JOptionPane.INFORMATION_MESSAGE);
        }
    }

    private void scheduleAi() {
        if (!gameActive || settingsOpen) return;
        var state = snapshot();
        if (busy || state.current() == 0 || state.phase() == Phase.FINISHED || !isDisplayable()) return;
        busy = true;
        long token = generation;
        var currentEngine = engine;
        int p = state.current();
        var view = engine.viewFor(p);
        var random = randoms[p];
        timer = new javax.swing.Timer(aiDelay, e -> {
            worker = new SwingWorker<>() {
                @Override protected AiAction doInBackground() { return AiAction.choose(view, strategies[p], random); }
                @Override protected void done() {
                    if (token != generation || currentEngine != engine || !isDisplayable()) return;
                    try {
                        var decision = get();
                        applyActionWithSound(() -> decision.apply(engine));
                        busy = false;
                        selected = null;
                        selectedValue = null;
                        render();
                    } catch (CancellationException ignored) {
                        busy = false;
                    } catch (Exception ex) {
                        busy = false;
                        JOptionPane.showMessageDialog(GameFrame.this, "AI 진행 오류: " + ex.getMessage() + "\n새 게임을 시작해 주세요.", "오류", JOptionPane.ERROR_MESSAGE);
                    }
                }
            };
            worker.execute();
        });
        timer.setRepeats(false);
        timer.start();
    }

    private void focusNextAction() {
        var stage = guide.stage();
        long token = generation;
        SwingUtilities.invokeLater(() -> {
            if (!gameActive || token != generation || guide == null || guide.stage() != stage || !isDisplayable()) return;
            gamePanel.validate();
            Rectangle area = switch (stage) {
                case DRAW -> board.getComponent(3).getBounds().union(board.getComponent(4).getBounds());
                case TARGET -> board.getComponent(0).getBounds().union(board.getComponent(2).getBounds());
                case PLACE, PENALTY -> board.getComponent(4).getBounds();
                default -> null;
            };
            if (area != null) board.scrollRectToVisible(area);
            if (stage == TurnGuide.Stage.PLACE || stage == TurnGuide.Stage.PENALTY || stage == TurnGuide.Stage.TARGET) {
                var button = firstHighlighted(board);
                if (button != null) button.scrollRectToVisible(new Rectangle(0, 0, button.getWidth(), button.getHeight()));
            }
        });
    }

    private JComponent firstHighlighted(Container parent) {
        for (var component : parent.getComponents()) {
            if (component instanceof JComponent jc && Boolean.TRUE.equals(jc.getClientProperty("nextAction"))) return jc;
            if (component instanceof Container container) {
                var found = firstHighlighted(container);
                if (found != null) return found;
            }
        }
        return null;
    }

    private void showRules() {
        sounds.play(SoundEffect.CLICK);
        if (rulesDialog != null && rulesDialog.isDisplayable()) { rulesDialog.toFront(); return; }
        rulesDialog = new JDialog(this, "규칙 안내", false);
        rulesDialog.setName("rulesDialog");
        var text = new JTextArea(RULES);
        text.setFont(FONT); text.setEditable(false); text.setLineWrap(true); text.setWrapStyleWord(true);
        text.setMargin(new Insets(22, 22, 22, 22)); text.setForeground(TEXT); text.setBackground(PANEL);
        text.setCaretPosition(0);
        rulesDialog.add(new JScrollPane(text));
        rulesDialog.setSize(640, 690);
        rulesDialog.setLocationRelativeTo(this);
        rulesDialog.setDefaultCloseOperation(WindowConstants.DISPOSE_ON_CLOSE);
        rulesDialog.setVisible(true);
    }

    private void applyActionWithSound(Runnable action) {
        var before = snapshot();
        action.run();
        var after = snapshot();
        SoundEffect effect;
        if (after.phase() == Phase.FINISHED) effect = after.winner() == 0 ? SoundEffect.WIN : SoundEffect.LOSE;
        else if (after.history().size() > before.history().size())
            effect = after.history().getLast().correct() ? SoundEffect.CORRECT : SoundEffect.INCORRECT;
        else effect = switch (before.phase()) {
            case DRAW -> SoundEffect.DRAW;
            case PLACE, PENALTY -> SoundEffect.PLACE;
            default -> SoundEffect.CLICK;
        };
        sounds.play(effect);
    }

    private static final class TileButton extends JButton {
        private final PlayerView.Tile tile;
        private final boolean selected;
        private final boolean selectable;
        private final boolean highlight;
        TileButton(PlayerView.Tile tile, boolean selected, boolean selectable, boolean highlight) {
            this.tile = tile; this.selected = selected; this.selectable = selectable;
            this.highlight = highlight;
            putClientProperty("nextAction", highlight);
            setPreferredSize(new Dimension(66, 76)); setBorderPainted(false); setContentAreaFilled(false);
            setFocusPainted(false); setFont(FONT); setEnabled(selectable);
            setToolTipText(tile.color().label() + " " + tile.label() + " · " + (tile.revealed() ? "공개" : "비공개"));
            getAccessibleContext().setAccessibleName(getToolTipText());
            if (selectable) setCursor(Cursor.getPredefinedCursor(Cursor.HAND_CURSOR));
        }
        @Override protected void paintComponent(Graphics g) {
            var g2 = (Graphics2D) g.create();
            g2.setRenderingHint(RenderingHints.KEY_ANTIALIASING, RenderingHints.VALUE_ANTIALIAS_ON);
            boolean black = tile.color() == TileColor.BLACK;
            g2.setColor(black ? new Color(12, 16, 23) : new Color(233, 230, 220));
            g2.fillRoundRect(2, 2, getWidth() - 5, getHeight() - 5, 12, 12);
            g2.setStroke(new BasicStroke(highlight || selected ? 3f : 1.2f));
            g2.setColor(highlight ? GUIDE_YELLOW : selected ? SELECTED : tile.revealed() ? GOLD : selectable ? new Color(119, 143, 164) : LINE);
            g2.drawRoundRect(2, 2, getWidth() - 5, getHeight() - 5, 12, 12);
            g2.setColor(black ? TEXT : BG);
            g2.setFont(FONT.deriveFont(Font.BOLD, tile.value() != null && tile.value() == PlayerView.JOKER ? 20f : 28f));
            String value = tile.label();
            int width = g2.getFontMetrics().stringWidth(value);
            g2.drawString(value, (getWidth() - width) / 2, 40);
            g2.setFont(FONT.deriveFont(10f));
            String visibility = tile.revealed() ? "공개" : "비공개";
            g2.drawString(visibility, (getWidth() - g2.getFontMetrics().stringWidth(visibility)) / 2, 61);
            g2.dispose();
        }
    }
}
