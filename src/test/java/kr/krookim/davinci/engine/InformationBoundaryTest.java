package kr.krookim.davinci.engine;

import kr.krookim.davinci.ai.*;
import org.junit.jupiter.api.Test;
import java.util.*;
import static kr.krookim.davinci.engine.GameEngine.Spec;
import static kr.krookim.davinci.engine.TileColor.*;
import static org.junit.jupiter.api.Assertions.*;

class InformationBoundaryTest {
    @Test void changingOnlySecretAnswersCannotChangeTheViewCandidatesOrDecision() {
        var e1 = new GameEngine(List.of(List.of(new Spec(BLACK, 2)), List.of(new Spec(WHITE, 3), new Spec(BLACK, 8)),
                List.of(new Spec(WHITE, 0, true)), List.of(new Spec(BLACK, 0, true))), List.of(), 0);
        var e2 = new GameEngine(List.of(List.of(new Spec(BLACK, 2)), List.of(new Spec(WHITE, 4), new Spec(BLACK, 9)),
                List.of(new Spec(WHITE, 0, true)), List.of(new Spec(BLACK, 0, true))), List.of(), 0);
        assertNotEquals(e1.viewFor(1), e2.viewFor(1));
        assertEquals(e1.viewFor(0), e2.viewFor(0));
        assertEquals(new CandidateSolver().candidates(e1.viewFor(0)), new CandidateSolver().candidates(e2.viewFor(0)));
        for (var p : Personality.values()) for (int seed = 0; seed < 20; seed++) {
            var ai = new DeductionAi(p);
            assertEquals(ai.chooseGuess(e1.viewFor(0), new Random(seed)), ai.chooseGuess(e2.viewFor(0), new Random(seed)));
            assertEquals(ai.shouldContinue(e1.viewFor(0)), ai.shouldContinue(e2.viewFor(0)));
        }
    }

    @Test void trueAnswersSurviveEveryObservationAcrossSeededCompleteGames() {
        var solver = new CandidateSolver();
        boolean sawHumanEliminatedWhileAiContinued = false;
        int checkedSnapshots = 0;
        for (int seed = 0; seed < 50; seed++) {
            var e = new GameEngine(seed);
            var strategies = List.of(new RandomAi(), new DeductionAi(Personality.AGGRESSIVE),
                    new DeductionAi(Personality.BALANCED), new DeductionAi(Personality.CAUTIOUS));
            Random[] randoms = {new Random(seed + 10), new Random(seed + 20), new Random(seed + 30), new Random(seed + 40)};
            int actions = 0;
            while (e.viewFor(0).phase() != Phase.FINISHED) {
                assertTrue(++actions < 2000, "Game stalled for seed " + seed);
                var truth = new HashMap<Long, Integer>();
                for (int p = 0; p < 4; p++) for (var t : e.viewFor(p).players().get(p).tiles()) truth.put(t.id(), t.value());
                for (int viewer = 0; viewer < 4; viewer++) {
                    var v = e.viewFor(viewer);
                    var candidates = solver.candidates(v);
                    for (var p : v.players()) for (var t : p.tiles()) {
                        if (p.index() == viewer || t.revealed()) assertEquals(truth.get(t.id()), t.value());
                        else {
                            assertNull(t.value());
                            assertTrue(candidates.get(t.id()).contains(truth.get(t.id())),
                                    "Removed truth: seed=" + seed + " viewer=" + viewer + " tile=" + t.id());
                        }
                    }
                    if (v.held() != null && viewer != v.current() && !v.held().revealed()) assertNull(v.held().value());
                    checkedSnapshots++;
                }
                var state = e.viewFor(0);
                if (state.players().getFirst().eliminated()) sawHumanEliminatedWhileAiContinued = true;
                int p = state.current();
                AiAction.choose(e.viewFor(p), strategies.get(p), randoms[p]).apply(e);
            }
            var finalState = e.viewFor(0);
            assertEquals(1, finalState.players().stream().filter(p -> !p.eliminated()).count());
            assertFalse(finalState.players().get(finalState.winner()).eliminated());
        }
        assertTrue(checkedSnapshots > 5000);
        assertTrue(sawHumanEliminatedWhileAiContinued);
    }
}
