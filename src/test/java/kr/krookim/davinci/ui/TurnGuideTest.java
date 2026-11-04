package kr.krookim.davinci.ui;

import kr.krookim.davinci.engine.*;
import org.junit.jupiter.api.Test;
import javax.swing.JLabel;
import java.util.List;
import static kr.krookim.davinci.ui.TurnGuide.Stage.*;
import static org.junit.jupiter.api.Assertions.*;

class TurnGuideTest {
    private PlayerView state(Phase phase, boolean empty, boolean initial, boolean revealed, int current, boolean eliminated) {
        var own = new PlayerView.Player(0, "나", List.of(new PlayerView.Tile(1, TileColor.BLACK, 2, eliminated)), eliminated);
        var opponent = new PlayerView.Player(1, "공격형 AI", List.of(new PlayerView.Tile(2, TileColor.WHITE, null, false)), false);
        var held = phase == Phase.DRAW || empty ? null : new PlayerView.Tile(3, TileColor.WHITE, initial ? -1 : 5, revealed);
        return new PlayerView(0, current, 1, phase, List.of(own, opponent), held, empty ? 0 : 1, empty ? 0 : 2,
                List.of(), List.of(), List.of(0, 1), revealed, initial, phase == Phase.FINISHED ? 1 : null);
    }

    @Test void guessingRequiresAnExplicitTargetAndValueIncludingZeroAndJoker() {
        var v = state(Phase.GUESS, false, false, false, 0, false);
        assertEquals(TARGET, TurnGuide.from(v, null, null).stage());
        assertEquals(VALUE, TurnGuide.from(v, 2L, null).stage());
        assertEquals(CONFIRM, TurnGuide.from(v, 2L, 0).stage());
        assertEquals(CONFIRM, TurnGuide.from(v, 2L, -1).stage());
    }

    @Test void placementExplainsPreparationHiddenInsertionAndWrongGuessRevelation() {
        var initial = TurnGuide.from(state(Phase.PLACE, false, true, false, 0, false), null, null);
        assertEquals(PLACE, initial.stage()); assertTrue(initial.title().contains("준비"));
        assertTrue(initial.instruction().contains("여기"));
        assertTrue(TurnGuide.from(state(Phase.PLACE, false, false, false, 0, false), null, null).instruction().contains("숨겨"));
        assertTrue(TurnGuide.from(state(Phase.PLACE, false, false, true, 0, false), null, null).instruction().contains("오답"));
    }

    @Test void emptyPileSkipsDrawingAndWrongGuessesExplainChoosingAnOwnTile() {
        var v = state(Phase.GUESS, true, false, false, 0, false);
        var guide = TurnGuide.from(v, null, null);
        assertEquals(TARGET, guide.stage()); assertTrue(guide.instruction().contains("건너"));
        var rail = new TurnStepsPanel(); rail.update(guide, v);
        assertTrue(((JLabel) rail.getComponent(0)).getText().contains("생략"));
        var penalty = TurnGuide.from(state(Phase.PENALTY, true, false, false, 0, false), null, null);
        assertEquals(PENALTY, penalty.stage()); assertTrue(penalty.instruction().contains("내 패"));
    }

    @Test void aiTurnsAndEliminationShowWaitingWhileFinishedGamesShowResults() {
        assertEquals(WAIT, TurnGuide.from(state(Phase.DRAW, false, false, false, 1, false), null, null).stage());
        var spectator = TurnGuide.from(state(Phase.GUESS, true, false, false, 1, true), null, null);
        assertTrue(spectator.instruction().contains("관전")); assertEquals(0, spectator.step());
        assertEquals(FINISHED, TurnGuide.from(state(Phase.FINISHED, true, false, false, 1, true), null, null).stage());
    }

    @Test void drawingStepIsNotSkippedBeforeATileHasBeenDrawn() {
        var v = state(Phase.DRAW, false, false, false, 0, false);
        var guide = TurnGuide.from(v, null, null); assertEquals(DRAW, guide.stage());
        var rail = new TurnStepsPanel(); rail.update(guide, v);
        assertFalse(((JLabel) rail.getComponent(0)).getText().contains("생략"));
    }
}
