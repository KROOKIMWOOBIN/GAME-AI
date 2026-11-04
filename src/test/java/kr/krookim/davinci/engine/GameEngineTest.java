package kr.krookim.davinci.engine;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import java.util.*;
import static kr.krookim.davinci.engine.GameEngine.Spec;
import static kr.krookim.davinci.engine.PlayerView.JOKER;
import static kr.krookim.davinci.engine.TileColor.*;
import static org.junit.jupiter.api.Assertions.*;

class GameEngineTest {
    private Spec b(int n) { return new Spec(BLACK, n); }
    private Spec w(int n) { return new Spec(WHITE, n); }
    private Spec open(TileColor c, int n) { return new Spec(c, n, true); }
    private GameEngine standard(List<Spec> pool) {
        return new GameEngine(List.of(List.of(b(2), w(6)), List.of(w(3), b(8)),
                List.of(open(WHITE, 0)), List.of(open(BLACK, 0))), pool, 0);
    }
    private long target(GameEngine e) { return e.viewFor(0).players().get(1).tiles().getFirst().id(); }
    private void placeFirst(GameEngine e) { var v = e.viewFor(e.viewFor(0).current()); e.place(v.legalPositions().getFirst()); }

    @ParameterizedTest @ValueSource(longs = {0, 1, 5, 99, 20261104, -9})
    void dealsThreeEachAndPreservesSortedNumbersWithUniqueOpaqueIds(long seed) {
        var e = new GameEngine(seed);
        int initial = 0;
        while (e.viewFor(0).initialPlacement()) { placeFirst(e); assertTrue(++initial <= 2); }
        var v = e.viewFor(0);
        assertEquals(14, v.blackRemaining() + v.whiteRemaining());
        var ids = new HashSet<Long>();
        for (int p = 0; p < 4; p++) {
            var row = e.viewFor(p).players().get(p).tiles();
            assertEquals(3, row.size());
            int last = -1;
            for (var t : row) {
                assertTrue(ids.add(t.id()));
                if (t.value() == JOKER) continue;
                int rank = t.value() * 2 + t.color().ordinal();
                assertTrue(rank > last); last = rank;
            }
        }
        assertEquals(12, ids.size());
    }

    @Test void allViewListsAreImmutableAndSecretsAreRedacted() {
        var e = standard(List.of(w(5)));
        var v = e.viewFor(0);
        assertNotNull(v.players().getFirst().tiles().getFirst().value());
        assertNull(v.players().get(1).tiles().getFirst().value());
        assertEquals(0, v.players().get(2).tiles().getFirst().value());
        assertThrows(UnsupportedOperationException.class, () -> v.players().clear());
        assertThrows(UnsupportedOperationException.class, () -> v.players().getFirst().tiles().clear());
        e.draw(WHITE);
        assertEquals(5, e.viewFor(0).held().value());
        assertNull(e.viewFor(1).held().value());
        assertEquals(Phase.DRAW, v.phase());
    }

    @Test void bothInitialJokersArePlacedIndependentlyAndTheirPositionsStayPrivate() {
        var e = new GameEngine(3);
        var first = e.viewFor(0);
        assertTrue(first.initialPlacement());
        assertEquals(0, first.current());
        assertEquals(JOKER, first.held().value());
        long firstId = first.held().id();
        e.place(0);
        var second = e.viewFor(0);
        assertTrue(second.initialPlacement());
        assertEquals(JOKER, second.held().value());
        assertNotEquals(firstId, second.held().id());
        e.place(second.legalPositions().getLast());
        var ready = e.viewFor(0);
        assertFalse(ready.initialPlacement());
        assertEquals(3, ready.players().getFirst().tiles().size());
        assertEquals(firstId, ready.players().getFirst().tiles().getFirst().id());
        assertEquals(1, ready.log().size(), "Initial private insertions must not be logged.");
        for (var t : e.viewFor(1).players().getFirst().tiles()) assertNull(t.value());
    }

    @Test void firstGuessIsMandatoryAndInvalidActionsDoNotMutateState() {
        var e = standard(List.of(w(5)));
        var before = e.viewFor(0);
        assertThrows(IllegalStateException.class, e::stop);
        assertThrows(IllegalStateException.class, () -> e.guess(target(e), 3));
        assertThrows(IllegalArgumentException.class, () -> e.draw(BLACK));
        assertEquals(before, e.viewFor(0));
        e.draw(WHITE);
        var guessed = e.viewFor(0);
        assertThrows(IllegalStateException.class, e::stop);
        assertThrows(IllegalStateException.class, e::continueGuessing);
        assertThrows(IllegalArgumentException.class, () -> e.guess(-20, 3));
        assertThrows(IllegalArgumentException.class, () -> e.guess(target(e), 12));
        assertThrows(IllegalArgumentException.class, () -> e.guess(guessed.players().getFirst().tiles().getFirst().id(), 2));
        assertEquals(guessed, e.viewFor(0));
    }

    @Test void hitAllowsContinueAndDoesNotDrawAgain() {
        var e = standard(List.of(w(5), b(9)));
        e.draw(WHITE);
        assertTrue(e.guess(target(e), 3));
        assertEquals(Phase.DECIDE, e.viewFor(0).phase());
        assertTrue(e.viewFor(0).players().get(1).tiles().getFirst().revealed());
        e.continueGuessing();
        assertEquals(Phase.GUESS, e.viewFor(0).phase());
        assertEquals(1, e.viewFor(0).blackRemaining());
        assertThrows(IllegalArgumentException.class, () -> e.guess(target(e), 3));
    }

    @Test void stoppingInsertsHiddenAndPassesTurnSkippingEliminated() {
        var e = standard(List.of(w(5)));
        e.draw(WHITE); e.guess(target(e), 3); e.stop();
        assertEquals(Phase.PLACE, e.viewFor(0).phase());
        assertEquals(List.of(1), e.viewFor(0).legalPositions());
        e.place(1);
        assertEquals(1, e.viewFor(0).current());
        assertEquals(Phase.GUESS, e.viewFor(0).phase());
        assertEquals(2, e.viewFor(0).turn());
        assertNull(e.viewFor(1).players().getFirst().tiles().get(1).value());
        // Player 1 hits, then stops: players 2 and 3 have already been eliminated.
        long own = e.viewFor(1).players().getFirst().tiles().getFirst().id();
        e.guess(own, 2); e.stop();
        assertEquals(0, e.viewFor(0).current());
    }

    @Test void missPublishesOnlyDrawnTileThenInsertsItRevealed() {
        var e = standard(List.of(w(5)));
        e.draw(WHITE);
        assertFalse(e.guess(target(e), 4));
        var v = e.viewFor(1);
        assertEquals(Phase.PLACE, v.phase());
        assertEquals(5, v.held().value());
        assertTrue(v.held().revealed());
        assertFalse(v.players().get(1).tiles().getFirst().revealed());
        assertNull(e.viewFor(0).players().get(1).tiles().getFirst().value());
        placeFirst(e);
        assertTrue(e.viewFor(1).players().getFirst().tiles().get(1).revealed());
        assertFalse(e.viewFor(1).history().getFirst().correct());
    }

    @Test void blackPrecedesWhiteOfTheSameNumberAndIllegalPlacementIsAtomic() {
        var e = new GameEngine(List.of(List.of(b(5), b(9)), List.of(w(3)),
                List.of(open(WHITE, 0)), List.of(open(BLACK, 0))), List.of(w(5)), 0);
        e.draw(WHITE); e.guess(target(e), 4);
        assertEquals(List.of(1), e.viewFor(0).legalPositions());
        var before = e.viewFor(0);
        assertThrows(IllegalArgumentException.class, () -> e.place(0));
        assertEquals(before, e.viewFor(0));
        e.place(1);
        assertEquals(List.of(BLACK, WHITE, BLACK), e.viewFor(0).players().getFirst().tiles().stream().map(PlayerView.Tile::color).toList());
    }

    @Test void numericInsertionHasMultipleLegalGapsAroundJokerAndDoesNotMoveIt() {
        var e = new GameEngine(List.of(List.of(b(2), w(JOKER), b(8)), List.of(w(3), w(10)),
                List.of(open(WHITE, 0)), List.of(open(BLACK, 0))), List.of(w(5)), 0);
        long jokerId = e.viewFor(0).players().getFirst().tiles().get(1).id();
        e.draw(WHITE); e.guess(target(e), 4);
        assertEquals(List.of(1, 2), e.viewFor(0).legalPositions());
        e.place(1);
        var row = e.viewFor(0).players().getFirst().tiles();
        assertEquals(jokerId, row.get(2).id());
        assertEquals(List.of(2, 5, JOKER, 8), row.stream().map(PlayerView.Tile::value).toList());
    }

    @Test void drawnJokerCanBeInsertedAtEveryGapAndGuessedAsJoker() {
        var e = standard(List.of(w(JOKER)));
        e.draw(WHITE); e.guess(target(e), 4);
        assertEquals(List.of(0, 1, 2), e.viewFor(0).legalPositions());
        e.place(0);
        assertEquals(JOKER, e.viewFor(1).players().getFirst().tiles().getFirst().value());
        var j = new GameEngine(List.of(List.of(b(2)), List.of(w(JOKER), b(8)),
                List.of(open(WHITE, 0)), List.of(open(BLACK, 0))), List.of(), 0);
        assertTrue(j.guess(target(j), JOKER));
    }

    @Test void emptyPoolMissRequiresChosenHiddenOwnTileAndCanEliminateActor() {
        var e = new GameEngine(List.of(List.of(b(2)), List.of(w(3)),
                List.of(open(WHITE, 0)), List.of(open(BLACK, 0))), List.of(), 0);
        assertEquals(Phase.GUESS, e.viewFor(0).phase());
        e.guess(target(e), 4);
        assertEquals(Phase.PENALTY, e.viewFor(0).phase());
        var before = e.viewFor(0);
        assertThrows(IllegalArgumentException.class, () -> e.revealPenalty(target(e)));
        assertEquals(before, e.viewFor(0));
        e.revealPenalty(before.players().getFirst().tiles().getFirst().id());
        assertEquals(Phase.FINISHED, e.viewFor(0).phase());
        assertEquals(1, e.viewFor(0).winner());
        assertTrue(e.viewFor(0).players().getFirst().eliminated());
    }

    @Test void finalOpponentRevealEndsImmediatelyAndRejectsFurtherActions() {
        var e = new GameEngine(List.of(List.of(b(2)), List.of(w(3)),
                List.of(open(WHITE, 0)), List.of(open(BLACK, 0))), List.of(b(9)), 0);
        e.draw(BLACK); e.guess(target(e), 3);
        assertEquals(Phase.FINISHED, e.viewFor(0).phase());
        assertEquals(0, e.viewFor(0).winner());
        assertNotNull(e.viewFor(0).held());
        assertThrows(IllegalStateException.class, e::stop);
        assertThrows(IllegalStateException.class, () -> e.draw(BLACK));
    }

    @Test void exhaustedPoolLetsActorChooseWhichOwnHiddenTileToReveal() {
        var e = standard(List.of());
        e.guess(target(e), 4);
        var own = e.viewFor(0).players().getFirst().tiles();
        e.revealPenalty(own.getLast().id());
        var after = e.viewFor(1).players().getFirst().tiles();
        assertFalse(after.getFirst().revealed());
        assertNull(after.getFirst().value());
        assertTrue(after.getLast().revealed());
        assertEquals(6, after.getLast().value());
        assertEquals(1, e.viewFor(0).current());
        assertEquals(Phase.GUESS, e.viewFor(0).phase());
    }

    @Test void wrongGuessRemainsAttachedToIdAfterTargetOwnerInsertsBeforeIt() {
        var e = standard(List.of(b(9), w(1)));
        long id = target(e);
        e.draw(BLACK); e.guess(id, 4); placeFirst(e);
        e.draw(WHITE);
        long ownTarget = e.viewFor(1).players().getFirst().tiles().getFirst().id();
        e.guess(ownTarget, 3); placeFirst(e);
        var v = e.viewFor(0);
        assertEquals(id, v.players().get(1).tiles().get(1).id());
        assertEquals(id, v.history().getFirst().tileId());
        assertEquals(1, v.history().getFirst().position());
        assertEquals(4, v.history().getFirst().value());
    }
}
