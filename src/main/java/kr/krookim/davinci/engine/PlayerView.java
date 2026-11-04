package kr.krookim.davinci.engine;

import java.util.List;

/** Immutable, redacted snapshot. No seed, deck order or hidden answers cross this boundary. */
public record PlayerView(int viewer, int current, int turn, Phase phase,
                         List<Player> players, Tile held, int blackRemaining, int whiteRemaining,
                         List<Guess> history, List<String> log, List<Integer> legalPositions,
                         boolean placementRevealed, boolean initialPlacement, Integer winner) {
    public static final int JOKER = -1;

    public PlayerView {
        players = List.copyOf(players);
        history = List.copyOf(history);
        log = List.copyOf(log);
        legalPositions = List.copyOf(legalPositions);
    }

    public record Tile(long id, TileColor color, Integer value, boolean revealed) {
        public String label() { return value == null ? "?" : value == JOKER ? "조커" : value.toString(); }
    }

    public record Player(int index, String name, List<Tile> tiles, boolean eliminated) {
        public Player { tiles = List.copyOf(tiles); }
        public long hiddenCount() { return tiles.stream().filter(t -> !t.revealed()).count(); }
    }

    public record Guess(int turn, int actor, int targetPlayer, long tileId, int position,
                        int value, boolean correct) { }

    public int remaining(TileColor color) { return color == TileColor.BLACK ? blackRemaining : whiteRemaining; }
    public boolean myTurn() { return viewer == current && phase != Phase.FINISHED; }
    public static String valueLabel(int value) { return value == JOKER ? "조커" : Integer.toString(value); }
}
