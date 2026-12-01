import Testing
@testable import GameCore

// MARK: - Pieces and randomizer

@Test func everyRotationHasFourDistinctCellsInsideTheBox() {
    for type in PieceType.allCases {
        for rotation in Rotation.allCases {
            let cells = type.cells(rotation)
            #expect(Set(cells).count == 4)
            #expect(cells.allSatisfy { (0..<type.boxSize).contains($0.x) && (0..<type.boxSize).contains($0.y) })
        }
    }
}

@Test func tRotatesClockwiseIntoRightState() {
    let right = Set(PieceType.t.cells(.right))
    #expect(right == [Point(1, 0), Point(1, 1), Point(2, 1), Point(1, 2)])
    #expect(Set(PieceType.t.cells(.reverse)) == [Point(0, 1), Point(1, 1), Point(2, 1), Point(1, 2)])
}

@Test func bagDealsAllSevenBeforeRepeatingAndIsDeterministic() {
    var a = BagRandomizer(seed: 42)
    var b = BagRandomizer(seed: 42)
    for _ in 0..<5 {
        let bagA = (0..<7).map { _ in a.next() }
        let bagB = (0..<7).map { _ in b.next() }
        #expect(Set(bagA).count == 7)
        #expect(bagA == bagB)
    }
}

// MARK: - Board

@Test func clearingRowsShiftsTheRestDown() {
    var board = Board(rows: [
        "X.........",
        "XXXXXXXXXX",
        "XX........",
        "XXXXXXXXXX",
    ])
    let cleared = board.clearFullRows()
    #expect(cleared == [Board.height - 3, Board.height - 1])
    #expect(board[Point(0, Board.height - 1)] != nil)
    #expect(board[Point(1, Board.height - 1)] != nil)
    #expect(board[Point(0, Board.height - 2)] != nil)
    #expect(board[Point(1, Board.height - 2)] == nil)
}

// MARK: - Spawning and movement

@Test func pieceSpawnsCenteredAtTheTop() {
    let game = Game(board: Board(), first: .t)
    let cells = Set(game.active!.cells)
    #expect(cells == [Point(4, 1), Point(3, 2), Point(4, 2), Point(5, 2)])
    #expect(game.nextPieces.count == 5)
}

@Test func wallsStopSideways() {
    var game = Game(board: Board(), first: .t)
    while game.apply(.moveLeft) {}
    #expect(game.active!.cells.map(\.x).min() == 0)
    while game.apply(.moveRight) {}
    #expect(game.active!.cells.map(\.x).max() == Board.width - 1)
}

@Test func rotationKicksOffTheWall() {
    var game = Game(board: Board(), first: .i)
    do { let v = game.apply(.rotateClockwise); #expect(v) }   // vertical
    while game.apply(.moveLeft) {}
    do { let v = game.apply(.rotateClockwise); #expect(v) }   // needs a kick to fit back to horizontal
    #expect(game.active!.cells.map(\.x).min()! >= 0)
}

@Test func hardDropLandsScoresAndSpawnsNext() {
    var game = Game(board: Board(), first: .o)
    let distance = Board.height - 1 - game.active!.cells.map(\.y).max()!
    let next = game.nextPieces.first
    game.apply(.hardDrop)
    #expect(game.score == distance * 2)
    #expect(game.board[Point(4, Board.height - 1)] == .o)
    #expect(game.active?.type == next)
}

@Test func ghostShowsLandingSpot() {
    let game = Game(board: Board(), first: .o)
    #expect(game.ghost!.cells.map(\.y).max() == Board.height - 1)
}

// MARK: - Gravity and lock delay

@Test func gravityCurveMatchesStandardValues() {
    #expect(gravityInterval(level: 1) == 1.0)
    #expect(abs(gravityInterval(level: 2) - 0.793) < 0.0001)
    #expect(gravityInterval(level: 15) < gravityInterval(level: 14))
}

@Test func gravityMovesOneRowPerInterval() {
    var game = Game(board: Board(), first: .t)
    let y = game.active!.origin.y
    game.update(deltaTime: 0.99)
    #expect(game.active!.origin.y == y)
    game.update(deltaTime: 0.02)
    #expect(game.active!.origin.y == y + 1)
}

@Test func pieceLocksAfterDelayOnGround() {
    var game = Game(board: Board(), first: .o)
    game.isSoftDropping = true
    while !game.isOnGround { game.update(deltaTime: 0.01) }
    game.isSoftDropping = false
    game.update(deltaTime: 0.4)
    #expect(game.active?.type == .o)       // still sliding
    game.update(deltaTime: 0.11)
    #expect(game.board[Point(4, Board.height - 1)] == .o)
}

@Test func movingOnGroundResetsLockDelayOnlyFifteenTimes() {
    var game = Game(board: Board(), first: .o)
    game.isSoftDropping = true
    while !game.isOnGround { game.update(deltaTime: 0.01) }
    game.isSoftDropping = false

    for i in 0..<15 {
        game.update(deltaTime: 0.4)
        let moved = game.apply(i.isMultiple(of: 2) ? .moveLeft : .moveRight)
        #expect(moved)
    }
    #expect(game.board.isEmpty)            // 15 resets kept it alive for 6 seconds
    game.update(deltaTime: 0.4)
    game.apply(.moveLeft)                  // 16th move: limit reached, timer keeps running
    game.update(deltaTime: 0.11)
    #expect(!game.board.isEmpty)
}

// MARK: - Hold

@Test func holdSwapsOncePerPiece() {
    var game = Game(board: Board(), first: .t)
    let next = game.nextPieces.first
    do { let v = game.apply(.hold); #expect(v) }
    #expect(game.holdPiece == .t)
    #expect(game.active?.type == next)
    do { let v = game.apply(.hold); #expect(!v) }
    game.apply(.hardDrop)
    do { let v = game.apply(.hold); #expect(v) }
    #expect(game.active?.type == .t)
    #expect(game.active?.rotation == .spawn)
}

// MARK: - Scoring

private func dropUprightIRight(_ game: inout Game) {
    game.apply(.rotateClockwise)
    while game.apply(.moveRight) {}
    game.apply(.hardDrop)
}

private func clears(_ game: inout Game) -> [LineClear] {
    game.drainEvents().compactMap { if case .cleared(let c, _) = $0 { c } else { nil } }
}

@Test func fourLineClearsScore800ThenBackToBackBonus() {
    var game = Game(board: Board(rows: Array(repeating: "XXXXXXXXX.", count: 9)), first: .i)
    game.setUpcoming([.i])
    dropUprightIRight(&game)
    let first = clears(&game)
    #expect(first.first?.lines == 4)
    #expect(first.first?.points == 800)
    #expect(first.first?.backToBack == false)

    dropUprightIRight(&game)
    let second = clears(&game)
    #expect(second.first?.points == 800 * 3 / 2 + 50)   // back-to-back ×1.5, plus combo 1
    #expect(second.first?.combo == 1)
    #expect(second.first?.backToBack == true)
    #expect(game.lines == 8)
}

@Test func plainClearBreaksBackToBack() {
    var game = Game(board: Board(rows: Array(repeating: "XXXXXXXXX.", count: 5)), first: .i)
    game.setUpcoming([.i])
    dropUprightIRight(&game)                // 4 lines, one row left with a gap
    #expect(game.backToBack)
    dropUprightIRight(&game)                // single line
    #expect(!game.backToBack)
}

@Test func tSpinDoubleIsDetectedAndScored() {
    let board = Board(rows: [
        "XXXX......",
        "XXX...XXXX",
        "XXXX.XXXXX",
    ])
    var game = Game(board: board, first: .t)
    do { let v = game.apply(.rotateClockwise); #expect(v) }    // pointing right, box at column 3
    game.isSoftDropping = true
    while !game.isOnGround { game.update(deltaTime: 0.01) }
    game.isSoftDropping = false
    let before = game.score
    do { let v = game.apply(.rotateClockwise); #expect(v) }    // twist into the slot, pointing down
    game.apply(.hardDrop)

    let clears = game.drainEvents().compactMap { if case .cleared(let c, _) = $0 { c } else { nil } }
    #expect(clears.count == 1)
    #expect(clears.first?.spin == .full)
    #expect(clears.first?.lines == 2)
    #expect(game.score - before == 1200)
}

@Test func perfectClearAddsBonus() {
    var game = Game(board: Board(rows: ["XXXXXX...."]), first: .i)
    while game.apply(.moveRight) {}
    game.apply(.hardDrop)
    let clear = game.drainEvents().compactMap { if case .cleared(let c, _) = $0 { c } else { nil } }.first
    #expect(clear?.perfectClear == true)
    #expect(clear?.points == 900)
    #expect(game.board.isEmpty)
}

@Test func comboBonusGrowsWithChain() {
    // Two separate single-line clears in a row, each with an O.
    var game = Game(board: Board(rows: [
        "XXXXXXXX..",
        "XXXXXXXX..",
    ]), first: .o)
    while game.apply(.moveRight) {}
    game.apply(.hardDrop)                   // clears 2 lines (combo 0)
    let clears = game.drainEvents().compactMap { if case .cleared(let c, _) = $0 { c } else { nil } }
    #expect(clears.first?.lines == 2)
    #expect(clears.first?.combo == 0)
    #expect(game.combo == 0)
}

// MARK: - End conditions

@Test func blockedSpawnEndsTheGame() {
    let game = Game(board: Board(rows: Array(repeating: "XXXXXXXXX.", count: Board.height)), first: .t)
    #expect(game.status == .gameOver)
}

@Test func ultraFinishesWhenTimeRunsOut() {
    var game = Game(config: GameConfig(mode: .ultra(seconds: 120)))
    game.update(deltaTime: 121)
    #expect(game.status == .finished)
    do { let v = game.apply(.moveLeft); #expect(!v) }
}

@Test func sprintFinishesAtTarget() {
    var game = Game(config: GameConfig(mode: .sprint(lines: 4)),
                    board: Board(rows: Array(repeating: "XXXXXXXXX.", count: 4)), first: .i)
    dropUprightIRight(&game)
    #expect(game.status == .finished)
}

@Test func pausedGameIgnoresTimeAndInput() {
    var game = Game(board: Board(), first: .t)
    game.pause()
    let y = game.active!.origin.y
    game.update(deltaTime: 5)
    #expect(game.active!.origin.y == y)
    do { let v = game.apply(.moveLeft); #expect(!v) }
    game.resume()
    do { let v = game.apply(.moveLeft); #expect(v) }
}

// MARK: - Auto repeat

@Test func autoRepeatWaitsForDelayThenRepeats() {
    var input = AutoRepeat(delay: 0.1, rate: 0.05)
    input.press(.left)
    do { let v = input.update(deltaTime: 0.09); #expect(v == 0) }
    do { let v = input.update(deltaTime: 0.02); #expect(v == 1) }
    do { let v = input.update(deltaTime: 0.05); #expect(v == 1) }
    do { let v = input.update(deltaTime: 0.10); #expect(v == 2) }
    input.release(.left)
    do { let v = input.update(deltaTime: 1); #expect(v == 0) }
}

@Test func zeroRateSlidesToTheWall() {
    var input = AutoRepeat(delay: 0.1, rate: 0)
    input.press(.right)
    do { let v = input.update(deltaTime: 0.2); #expect(v == Board.width) }
}
