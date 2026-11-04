package kr.krookim.davinci.ai;

import kr.krookim.davinci.engine.*;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import java.util.*;
import static kr.krookim.davinci.engine.PlayerView.JOKER;
import static kr.krookim.davinci.engine.TileColor.*;
import static org.junit.jupiter.api.Assertions.*;

class CandidateSolverTest {
    private PlayerView.Tile tile(long id, TileColor c, Integer v, boolean open) { return new PlayerView.Tile(id, c, v, open); }
    private PlayerView view(List<PlayerView.Tile> own, List<PlayerView.Tile> row, List<PlayerView.Guess> history) {
        return new PlayerView(0, 0, 1, Phase.DECIDE, List.of(
                new PlayerView.Player(0, "나", own, false), new PlayerView.Player(1, "상대", row, false),
                new PlayerView.Player(2, "탈락1", List.of(tile(80, WHITE, 0, true)), true),
                new PlayerView.Player(3, "탈락2", List.of(tile(90, WHITE, 1, true)), true)),
                null, 0, 0, history, List.of(), List.of(), false, false, null);
    }

    @Test void combinesOrderKnownValuesAndTargetSpecificFailedGuesses() {
        var v = view(List.of(tile(1, BLACK, 5, false), tile(2, BLACK, JOKER, false)),
                List.of(tile(10, BLACK, 3, true), tile(11, BLACK, null, false), tile(12, WHITE, 7, true)),
                List.of(new PlayerView.Guess(1, 2, 1, 11, 2, 6, false)));
        assertEquals(Set.of(4, 7), new CandidateSolver().candidates(v).get(11L));
        assertThrows(UnsupportedOperationException.class, () -> new CandidateSolver().candidates(v).get(11L).clear());
        assertTrue(new CandidateSolver().basicCandidates(v).get(11L).contains(11));
    }

    @Test void possibleJokerNeverBecomesAnUnconditionalNumericBoundary() {
        var failures = new ArrayList<PlayerView.Guess>();
        for (int n = 0; n <= 11; n++) if (n != 8) failures.add(new PlayerView.Guess(1, 2, 1, 10, 1, n, false));
        var v = view(List.of(tile(1, BLACK, 2, false)),
                List.of(tile(10, BLACK, null, false), tile(11, WHITE, null, false)), failures);
        var d = new CandidateSolver().candidates(v);
        assertEquals(Set.of(JOKER, 8), d.get(10L));
        assertTrue(d.get(11L).contains(4), "The left tile can be a joker, so the right tile can be 4.");
    }

    @Test void aJokerDoesNotResetOrderingBetweenTheNumberedTilesAroundIt() {
        var v = view(List.of(tile(1, BLACK, JOKER, false)),
                List.of(tile(10, BLACK, 7, true), tile(11, WHITE, JOKER, true), tile(12, BLACK, null, false)), List.of());
        assertEquals(Set.of(8, 9, 10, 11), new CandidateSolver().candidates(v).get(12L));
    }

    @Test void sameNumberAllowsBlackBeforeWhiteButNotTheReverse() {
        var v = view(List.of(tile(1, BLACK, JOKER, false)),
                List.of(tile(10, WHITE, 7, true), tile(11, BLACK, null, false)), List.of());
        assertFalse(new CandidateSolver().candidates(v).get(11L).contains(7));
        var v2 = view(List.of(tile(1, WHITE, JOKER, false)),
                List.of(tile(10, BLACK, 7, true), tile(11, WHITE, null, false)), List.of());
        assertTrue(new CandidateSolver().candidates(v2).get(11L).contains(7));
    }

    @Test void jokerUniquenessWithinARowAndGlobalSingletonsArePropagated() {
        var failures = new ArrayList<PlayerView.Guess>();
        for (int n = 0; n <= 11; n++) failures.add(new PlayerView.Guess(1, 2, 1, 10, 1, n, false));
        var v = view(List.of(tile(1, BLACK, 2, false)),
                List.of(tile(10, BLACK, null, false), tile(11, BLACK, null, false)), failures);
        var d = new CandidateSolver().candidates(v);
        assertEquals(Set.of(JOKER), d.get(10L));
        assertFalse(d.get(11L).contains(JOKER));
    }

    @ParameterizedTest @CsvSource({"1,true,true,true", "2,true,true,false", "4,true,false,false", "5,false,false,false"})
    void personalitiesUseTheSpecifiedContinuationThreshold(int count, boolean aggressive, boolean balanced, boolean cautious) {
        var v = view(List.of(tile(1, BLACK, JOKER, false)),
                List.of(tile(10, BLACK, 2, true), tile(11, BLACK, null, false), tile(12, BLACK, 3 + count, true)), List.of());
        assertEquals(count, new CandidateSolver().candidates(v).get(11L).size());
        assertEquals(aggressive, new DeductionAi(Personality.AGGRESSIVE).shouldContinue(v));
        assertEquals(balanced, new DeductionAi(Personality.BALANCED).shouldContinue(v));
        assertEquals(cautious, new DeductionAi(Personality.CAUTIOUS).shouldContinue(v));
    }

    @Test void targetTiePrefersOpponentWithFewerHiddenTiles() {
        var v = new PlayerView(0, 0, 1, Phase.GUESS, List.of(
                new PlayerView.Player(0, "나", List.of(tile(1, BLACK, JOKER, false), tile(2, WHITE, JOKER, false)), false),
                new PlayerView.Player(1, "한 개", List.of(tile(10, WHITE, 6, true), tile(11, WHITE, null, false), tile(12, WHITE, 8, true)), false),
                new PlayerView.Player(2, "두 개", List.of(tile(20, BLACK, 3, true), tile(21, BLACK, null, false), tile(22, BLACK, 5, true),
                        tile(23, WHITE, 9, true), tile(24, WHITE, null, false), tile(25, WHITE, 11, true)), false),
                new PlayerView.Player(3, "탈락", List.of(tile(30, WHITE, 0, true)), true)),
                null, 0, 0, List.of(), List.of(), List.of(), false, false, null);
        for (int seed = 0; seed < 20; seed++) {
            var choice = new DeductionAi(Personality.BALANCED).chooseGuess(v, new Random(seed));
            assertEquals(11L, choice.tileId()); assertEquals(7, choice.value());
        }
    }
}
