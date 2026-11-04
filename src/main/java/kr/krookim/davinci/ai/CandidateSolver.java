package kr.krookim.davinci.ai;

import kr.krookim.davinci.engine.*;
import java.util.*;

import static kr.krookim.davinci.engine.PlayerView.JOKER;

/** Sound row-order propagation, including optional jokers. Does not enumerate secret world states. */
public final class CandidateSolver {
    public Map<Long, Set<Integer>> basicCandidates(PlayerView view) {
        var known = new EnumMap<TileColor, Set<Integer>>(TileColor.class);
        for (TileColor c : TileColor.values()) known.put(c, new HashSet<>());
        for (var p : view.players()) for (var tile : p.tiles())
            if (tile.value() != null) known.get(tile.color()).add(tile.value());
        if (view.held() != null && view.held().value() != null)
            known.get(view.held().color()).add(view.held().value());
        var domains = new LinkedHashMap<Long, Set<Integer>>();
        for (var p : view.players()) if (p.index() != view.viewer()) {
            for (var tile : p.tiles()) if (!tile.revealed()) {
                var values = new TreeSet<Integer>();
                for (int v = JOKER; v <= 11; v++) if (!known.get(tile.color()).contains(v)) values.add(v);
                for (var guess : view.history()) if (!guess.correct() && guess.tileId() == tile.id()) values.remove(guess.value());
                domains.put(tile.id(), values);
            }
        }
        return domains;
    }

    public Map<Long, Set<Integer>> candidates(PlayerView view) {
        var domains = basicCandidates(view);
        boolean changed;
        do {
            changed = false;
            for (var player : view.players()) if (player.index() != view.viewer()) {
                var row = player.tiles();
                for (int i = 0; i < row.size(); i++) {
                    var tile = row.get(i);
                    if (tile.revealed()) continue;
                    var values = domains.get(tile.id());
                    for (int value : List.copyOf(values)) {
                        var memo = new HashMap<Integer, Boolean>();
                        if (!feasible(row, domains, i, value, 0, -1, 0, memo)) {
                            values.remove(value);
                            changed = true;
                        }
                    }
                    if (values.isEmpty()) throw new IllegalStateException("관측 정보에 합법적인 후보가 없습니다.");
                }
            }
            for (var player : view.players()) if (player.index() != view.viewer()) {
                for (var tile : player.tiles()) {
                    var values = domains.get(tile.id());
                    if (values == null || values.size() != 1) continue;
                    int single = values.iterator().next();
                    for (var other : view.players()) if (other.index() != view.viewer()) {
                        for (var t : other.tiles()) {
                            var d = domains.get(t.id());
                            if (t.id() != tile.id() && t.color() == tile.color() && d != null && d.remove(single)) {
                                changed = true;
                                if (d.isEmpty()) throw new IllegalStateException("중복 확정 후보입니다.");
                            }
                        }
                    }
                }
            }
        } while (changed);
        var immutable = new LinkedHashMap<Long, Set<Integer>>();
        domains.forEach((id, values) -> immutable.put(id, Collections.unmodifiableSet(new TreeSet<>(values))));
        return Collections.unmodifiableMap(immutable);
    }

    private boolean feasible(List<PlayerView.Tile> row, Map<Long, Set<Integer>> domains,
                             int fixedIndex, int fixedValue, int at, int last, int jokerMask,
                             Map<Integer, Boolean> memo) {
        if (at == row.size()) return true;
        int key = ((at * 25 + last + 1) * 4) + jokerMask;
        Boolean cached = memo.get(key);
        if (cached != null) return cached;
        var tile = row.get(at);
        Collection<Integer> options = at == fixedIndex ? List.of(fixedValue)
                : tile.revealed() ? List.of(tile.value()) : domains.get(tile.id());
        for (int value : options) {
            if (value == JOKER) {
                int bit = 1 << tile.color().ordinal();
                if ((jokerMask & bit) == 0 && feasible(row, domains, fixedIndex, fixedValue,
                        at + 1, last, jokerMask | bit, memo)) { memo.put(key, true); return true; }
            } else {
                int rank = value * 2 + tile.color().ordinal();
                if (rank > last && feasible(row, domains, fixedIndex, fixedValue,
                        at + 1, rank, jokerMask, memo)) { memo.put(key, true); return true; }
            }
        }
        memo.put(key, false);
        return false;
    }
}
