package kr.krookim.davinci.engine;

import java.util.*;

import static kr.krookim.davinci.engine.PlayerView.JOKER;

/** Rules only. All mutation is confined to the caller's thread (the EDT in the UI). */
public final class GameEngine {
    public static final List<String> DEFAULT_NAMES = List.of("나", "공격형 AI", "균형형 AI", "신중형 AI");
    private static final class Tile {
        final long id;
        final TileColor color;
        final int value;
        boolean revealed;
        Tile(long id, TileColor color, int value) { this.id = id; this.color = color; this.value = value; }
        int rank() { return value * 2 + color.ordinal(); }
    }
    // Package-private fixtures let rules tests build precise states without a production cheat API.
    record Spec(TileColor color, int value, boolean revealed) {
        Spec(TileColor color, int value) { this(color, value, false); }
    }
    private record InitialTile(int owner, Tile tile) { }
    private final List<List<Tile>> hands = new ArrayList<>();
    private final EnumMap<TileColor, List<Tile>> pool = new EnumMap<>(TileColor.class);
    private final List<String> names;
    private final List<PlayerView.Guess> history = new ArrayList<>();
    private final List<String> log = new ArrayList<>();
    private final Deque<InitialTile> initial = new ArrayDeque<>();
    private int current;
    private int firstPlayer;
    private int turn = 1;
    private Phase phase;
    private Tile held;
    private boolean placementRevealed;
    private boolean initialPlacement;
    private Integer winner;

    public GameEngine(long seed) { this(seed, DEFAULT_NAMES); }

    public GameEngine(long seed, List<String> names) {
        if (names.size() != 4) throw new IllegalArgumentException("참가자는 4명이어야 합니다.");
        this.names = List.copyOf(names);
        for (int i = 0; i < 4; i++) hands.add(new ArrayList<>());
        for (TileColor color : TileColor.values()) pool.put(color, new ArrayList<>());
        var specs = new ArrayList<Spec>();
        for (TileColor color : TileColor.values()) for (int n = JOKER; n <= 11; n++) specs.add(new Spec(color, n));
        var random = new Random(seed);
        Collections.shuffle(specs, random);
        // IDs are assigned AFTER shuffling, never encoded from a tile's answer.
        long id = 1;
        for (int p = 0; p < 4; p++) {
            for (int i = 0; i < 3; i++) {
                Spec spec = specs.removeFirst();
                var tile = new Tile(id++, spec.color(), spec.value());
                if (tile.value == JOKER) initial.add(new InitialTile(p, tile));
                else hands.get(p).add(tile);
            }
            hands.get(p).sort(Comparator.comparingInt(Tile::rank));
        }
        for (Spec spec : specs) pool.get(spec.color()).add(new Tile(id++, spec.color(), spec.value()));
        firstPlayer = random.nextInt(4);
        log.add("새 경기 · 각 3개 · " + names.get(firstPlayer) + " 선공");
        nextInitialOrStart();
    }

    GameEngine(List<List<Spec>> dealt, List<Spec> central, int first) {
        names = DEFAULT_NAMES;
        if (dealt.size() != 4) throw new IllegalArgumentException();
        long id = 1;
        for (var row : dealt) {
            var hand = new ArrayList<Tile>();
            for (Spec s : row) {
                var t = new Tile(id++, s.color(), s.value());
                t.revealed = s.revealed();
                hand.add(t);
            }
            hands.add(hand);
        }
        for (TileColor c : TileColor.values()) pool.put(c, new ArrayList<>());
        for (Spec s : central) pool.get(s.color()).add(new Tile(id++, s.color(), s.value()));
        firstPlayer = first;
        current = first;
        phase = central.isEmpty() ? Phase.GUESS : Phase.DRAW;
    }

    public PlayerView viewFor(int viewer) {
        if (viewer < 0 || viewer >= 4) throw new IllegalArgumentException("잘못된 참가자");
        var players = new ArrayList<PlayerView.Player>();
        for (int p = 0; p < 4; p++) {
            var tiles = new ArrayList<PlayerView.Tile>();
            for (Tile t : hands.get(p)) tiles.add(visible(t, p == viewer));
            players.add(new PlayerView.Player(p, names.get(p), tiles, eliminated(p)));
        }
        return new PlayerView(viewer, current, turn, phase, players,
                held == null ? null : visible(held, viewer == current),
                pool.get(TileColor.BLACK).size(), pool.get(TileColor.WHITE).size(),
                history, log, phase == Phase.PLACE && viewer == current ? legalPositions() : List.of(),
                placementRevealed, initialPlacement, winner);
    }

    private PlayerView.Tile visible(Tile tile, boolean own) {
        return new PlayerView.Tile(tile.id, tile.color, own || tile.revealed ? tile.value : null, tile.revealed);
    }

    public void draw(TileColor color) {
        require(Phase.DRAW);
        Objects.requireNonNull(color);
        if (pool.get(color).isEmpty()) throw new IllegalArgumentException("이 색의 중앙 타일이 없습니다.");
        held = pool.get(color).removeFirst();
        log.add(names.get(current) + " · " + color.label() + " 타일 뽑기");
        phase = Phase.GUESS;
    }

    public boolean guess(long tileId, int value) {
        require(Phase.GUESS);
        if (value < JOKER || value > 11) throw new IllegalArgumentException("숫자는 0~11 또는 조커입니다.");
        Tile target = null;
        int owner = -1;
        int position = -1;
        for (int p = 0; p < 4; p++) for (int i = 0; i < hands.get(p).size(); i++) {
            Tile t = hands.get(p).get(i);
            if (t.id == tileId) { target = t; owner = p; position = i + 1; }
        }
        if (target == null || owner == current || target.revealed || eliminated(owner))
            throw new IllegalArgumentException("상대의 비공개 타일을 선택하세요.");
        boolean correct = target.value == value;
        history.add(new PlayerView.Guess(turn, current, owner, tileId, position, value, correct));
        log.add("[" + turn + "] " + names.get(current) + " → " + names.get(owner) + " " + position + "번 "
                + target.color.label() + " = " + PlayerView.valueLabel(value) + " · " + (correct ? "정답" : "오답"));
        if (correct) {
            target.revealed = true;
            if (eliminated(owner)) log.add(names.get(owner) + " 탈락");
            if (!finishIfWinner()) phase = Phase.DECIDE;
        } else if (held != null) {
            preparePlacement(true);
        } else {
            phase = Phase.PENALTY;
            log.add("중앙 소진 · " + names.get(current) + "의 비공개 타일 하나를 공개해야 합니다.");
        }
        return correct;
    }

    public void continueGuessing() {
        require(Phase.DECIDE);
        phase = Phase.GUESS;
    }

    public void stop() {
        require(Phase.DECIDE);
        log.add(names.get(current) + " · 추측 멈추기");
        if (held != null) preparePlacement(false);
        else advanceTurn();
    }

    private void preparePlacement(boolean reveal) {
        phase = Phase.PLACE;
        placementRevealed = reveal;
        held.revealed = reveal;
    }

    public void place(int index) {
        require(Phase.PLACE);
        if (!legalPositions().contains(index)) throw new IllegalArgumentException("합법적인 삽입 위치를 선택하세요.");
        hands.get(current).add(index, held);
        // Initial arrangement is private: logging its owner/position would identify an unrevealed joker.
        if (!initialPlacement) log.add(names.get(current) + " · " + held.color.label() + " 타일 " + (index + 1) + "번 위치에 "
                + (placementRevealed ? PlayerView.valueLabel(held.value) + " 공개 배치" : "비공개 배치"));
        held = null;
        placementRevealed = false;
        if (initialPlacement) nextInitialOrStart();
        else {
            if (eliminated(current)) log.add(names.get(current) + " 탈락");
            advanceTurn();
        }
    }

    public void revealPenalty(long tileId) {
        require(Phase.PENALTY);
        Tile t = hands.get(current).stream().filter(x -> x.id == tileId && !x.revealed).findFirst()
                .orElseThrow(() -> new IllegalArgumentException("내 비공개 타일을 선택하세요."));
        t.revealed = true;
        log.add(names.get(current) + " · " + t.color.label() + " " + PlayerView.valueLabel(t.value) + " 페널티 공개");
        if (eliminated(current)) log.add(names.get(current) + " 탈락");
        advanceTurn();
    }

    private List<Integer> legalPositions() {
        var hand = hands.get(current);
        var legal = new ArrayList<Integer>();
        for (int index = 0; index <= hand.size(); index++) {
            int last = -1;
            boolean valid = true;
            for (int i = 0; i <= hand.size(); i++) {
                Tile t = i == index ? held : hand.get(i < index ? i : i - 1);
                if (t.value == JOKER) continue;
                if (t.rank() <= last) { valid = false; break; }
                last = t.rank();
            }
            if (valid) legal.add(index);
        }
        return legal;
    }

    private void nextInitialOrStart() {
        if (!initial.isEmpty()) {
            var next = initial.removeFirst();
            current = next.owner();
            held = next.tile();
            initialPlacement = true;
            phase = Phase.PLACE;
        } else {
            initialPlacement = false;
            current = firstPlayer;
            phase = remaining() > 0 ? Phase.DRAW : Phase.GUESS;
        }
    }

    private boolean eliminated(int player) {
        // During initial placement a player can temporarily have only zero/one numeric tiles.
        return !hands.get(player).isEmpty() && hands.get(player).stream().allMatch(t -> t.revealed);
    }

    private boolean finishIfWinner() {
        var alive = new ArrayList<Integer>();
        for (int p = 0; p < 4; p++) if (!eliminated(p)) alive.add(p);
        if (alive.size() == 1) {
            winner = alive.getFirst();
            phase = Phase.FINISHED;
            log.add(names.get(winner) + " 승리!");
            return true;
        }
        return false;
    }

    private void advanceTurn() {
        if (finishIfWinner()) return;
        do { current = (current + 1) % 4; } while (eliminated(current));
        turn++;
        phase = remaining() > 0 ? Phase.DRAW : Phase.GUESS;
    }

    private int remaining() { return pool.values().stream().mapToInt(List::size).sum(); }
    private void require(Phase expected) {
        if (phase != expected) throw new IllegalStateException("현재 단계에서 할 수 없는 행동입니다: " + phase);
    }
}
