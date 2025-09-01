extends TileMap

enum PLAYER{BLACK, WHITE}

@export var chessBoardSize: int = 8
@export var activePlayer: PLAYER = PLAYER.WHITE

const SOURCE_ID: Dictionary = { "board_tiles": 0, "pieces": 1 }
const LAYERS: Dictionary = { "board": 0, "possible_moves": 1, "highlight": 2, "pieces": 3 }

const CHESS_PIECE = "qkrnbp"
const NO_SELECTED_PIECE = Vector2i(-1, -1)

var board: Dictionary = {}
var kingChecked: String = ""
var pieceAtlasCoord: Dictionary = {}
var legal_moves: Array[Vector2i] = []
var attacking_coords: Array[Vector2i] = []
var selectedPiece: Vector2i = NO_SELECTED_PIECE

# New Move Position, Previously Moved Position, King Check

func _ready():
	_initBoardDictionary()
	_initPieceAtlasCoordDictionary()
	drawChessBoard()
	placePiecesOnBoard("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1")


func drawChessBoard() -> void:
	for row in range(chessBoardSize):
		for col in range(chessBoardSize):
			var atlas_coord = Vector2i.ZERO if (row + col) % 2 == 1 else Vector2i.RIGHT
			set_cell(LAYERS["board"], Vector2i(row, col), SOURCE_ID["board_tiles"], atlas_coord)


func _initPieceAtlasCoordDictionary() -> void:
	for idx in range(CHESS_PIECE.length()):
		var piece = CHESS_PIECE[idx]
		 
		pieceAtlasCoord[piece.to_lower()] = Vector2i(idx, 0)
		pieceAtlasCoord[piece.to_upper()] = Vector2i(idx, 1)


func placePiecesOnBoard(FEN: String) -> void:
	var piecePlacement:Array = FEN.split(' ')[0].split('/')
	
	if not piecePlacement.size() == chessBoardSize: return
	
	for row in piecePlacement.size():
		var rank = piecePlacement[row]
		var col = 0
		
		for value in rank:
			if value.is_valid_int(): col += value.to_int()
			else:
				var piecePosition:Vector2i = Vector2i(col, row)
				set_cell(LAYERS["pieces"], piecePosition, SOURCE_ID["pieces"], pieceAtlasCoord.get(value))
				col += 1
				board[piecePosition] = value


func _initBoardDictionary() -> void:
	for row in range(chessBoardSize):
		for col in range(chessBoardSize):
			board[Vector2i(row, col)] = null


func _input(event):
	if event.is_action_pressed("mouse_clicked"):
		var cellCoord:Vector2i = local_to_map(get_local_mouse_position())
		
		if not isCoordInBoard(cellCoord): return
	
		if not selectedPiece == NO_SELECTED_PIECE:
			if isCoordInBoard(selectedPiece) and is_cell_occupied(selectedPiece):
				clear_layer(LAYERS["possible_moves"])
				if is_cell_occupied(cellCoord) and not isPieceDifferent(board[selectedPiece], board[cellCoord]) and not selectedPiece == cellCoord:
					chessPieceSelected(cellCoord)
					return
				elif legal_moves.has(cellCoord):
					move_piece(cellCoord)
					clear_layer(LAYERS["highlight"])
					set_cell(LAYERS["highlight"], selectedPiece, SOURCE_ID["board_tiles"], Vector2i(4, 0))
					set_cell(LAYERS["highlight"], cellCoord, SOURCE_ID["board_tiles"], Vector2i(3, 0))
					if isKingInCheck(): pass
				selectedPiece = NO_SELECTED_PIECE
		elif is_cell_occupied(cellCoord) and getPieceColor(board[cellCoord]) == activePlayer:
			chessPieceSelected(cellCoord)


func chessPieceSelected(pieceCoord: Vector2i) -> void:
	selectedPiece = pieceCoord
	legal_moves.clear()
	
	var piece: String = board[selectedPiece]
	legal_moves = call(get_piece_type(piece) + "_legal_moves", piece, selectedPiece, kingChecked.is_empty())
	is_move_safe(piece, selectedPiece)
	highlight_positions()
	
	set_cell(LAYERS["possible_moves"], selectedPiece, SOURCE_ID["board_tiles"], Vector2i(2, 0))


func move_piece_on_board(prevCoords: Vector2i, newCoords: Vector2i, chess_board: Dictionary) -> void:
	chess_board[newCoords] = chess_board[prevCoords]
	chess_board[prevCoords] = null


func move_piece(newPos: Vector2i) -> void:
	set_cell(LAYERS["pieces"], newPos, SOURCE_ID["pieces"], pieceAtlasCoord.get(board[selectedPiece]))
	move_piece_on_board(selectedPiece, newPos, board)
	erase_cell(LAYERS["pieces"], selectedPiece)
	activePlayer = PLAYER.WHITE if activePlayer == PLAYER.BLACK else PLAYER.BLACK


func highlight_positions() -> void:
	for cell in legal_moves:
		if not get_cell_tile_data(LAYERS["highlight"], cell) == null: erase_cell(LAYERS["highlight"], cell)
		var tile_atlas_coord = Vector2i(5, 0) if is_cell_occupied(cell) and not is_piece_king(cell) else Vector2i(7, 0)
		set_cell(LAYERS["possible_moves"], cell, SOURCE_ID["board_tiles"], tile_atlas_coord)

func _process(_delta) -> void:
	$Label.text = str(local_to_map(get_local_mouse_position()))

func pawn_legal_moves(piece: String, coord: Vector2i, isKingChecked: bool) -> Array[Vector2i]:
	var possible_moves: Array[Vector2i] = []
	var direction := get_pawn_direction(piece)
	var target_position: Vector2i = coord + direction
	var base_position = (chessBoardSize - 2) if piece == 'P' else 1
	
	
	# Check for double step first
	if coord.y == base_position:
		var double_step_position: Vector2i = coord + (direction * 2)
		if isCoordInBoard(double_step_position) and not is_cell_occupied(double_step_position):
			if isKingChecked or (attacking_coords.has(double_step_position) and not isPieceDifferent(kingChecked, piece)):
				possible_moves.append(double_step_position)


	# Check for single step forward
	if isCoordInBoard(target_position) and not is_cell_occupied(target_position):
		if isKingChecked or (attacking_coords.has(target_position) and not isPieceDifferent(kingChecked, piece)):
			possible_moves.append(target_position)
	
	var diagonal_move := pawn_attack_moves(piece, target_position)
	if not diagonal_move.is_empty() and (isKingChecked or (not isPieceDifferent(kingChecked, piece) and attacking_coords.has(diagonal_move))):
		possible_moves.append_array(diagonal_move)

	return possible_moves


func rook_legal_moves(piece: String, coord: Vector2i, isKingChecked: bool) -> Array[Vector2i]:
	var directions: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
	return get_moves_in_directions(piece, coord, isKingChecked, directions)


func bishop_legal_moves(piece: String, coord: Vector2i, isKingChecked: bool) -> Array[Vector2i]:
	var directions: Array[Vector2i] = [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1)]
	return get_moves_in_directions(piece, coord, isKingChecked, directions)
  

func get_moves_in_directions(piece: String, coord: Vector2i, isKingChecked: bool, directions: Array[Vector2i]) -> Array[Vector2i]:
	var possible_moves: Array[Vector2i] = []
	for dir in directions:
		var target_position = coord + dir
		while isCoordInBoard(target_position):
			if is_cell_occupied(target_position):
				if isPieceDifferent(piece, board[target_position]):
					if isKingChecked or (not isPieceDifferent(kingChecked, piece) and attacking_coords.has(target_position)):
						possible_moves.append(target_position)
				break
	
			if isKingChecked or (not isPieceDifferent(kingChecked, piece) and attacking_coords.has(target_position)):
				possible_moves.append(target_position)
	
			target_position += dir
	return possible_moves


func knight_legal_moves(piece: String, coord: Vector2i, isKingChecked: bool) -> Array[Vector2i]:
	var directions := [
		Vector2i(2, 1), Vector2i(2, -1), 
		Vector2i(-2, 1), Vector2i(-2, -1), 
		Vector2i(1, 2), Vector2i(1, -2), 
		Vector2i(-1, 2), Vector2i(-1, -2) 
	]
	
	var possible_moves: Array[Vector2i] = []
	
	for dir in directions:
		var target_position = coord + dir
		if not isCoordInBoard(target_position): continue
		
		var is_target_occupied := is_cell_occupied(target_position)
		var is_different_piece := is_target_occupied and isPieceDifferent(piece, board[target_position])
		
		if not is_target_occupied or is_different_piece:
			if isKingChecked or (not isPieceDifferent(kingChecked, piece) and attacking_coords.has(target_position)):
				possible_moves.append(target_position)
	
	return possible_moves


func king_legal_moves(piece: String, coord: Vector2i, isKingChecked: bool) -> Array[Vector2i]:
	var possible_moves: Array[Vector2i] = []
	
	for direction in [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		var target_position = coord + direction
		if isCoordInBoard(target_position):
			if not is_cell_occupied(target_position):
				if isKingChecked or (not isPieceDifferent(kingChecked, piece) and not attacking_coords.has(target_position)):
					possible_moves.append(target_position)
			if is_cell_occupied(target_position) and isPieceDifferent(piece, board[target_position]):
				if isKingChecked or (not isPieceDifferent(kingChecked, piece) and not attacking_coords.has(target_position)): possible_moves.append(target_position)
	return possible_moves


func queen_legal_moves(piece: String, coord: Vector2i, isKingChecked: bool) -> Array[Vector2i]:
	return bishop_legal_moves(piece, coord, isKingChecked) + rook_legal_moves(piece, coord, isKingChecked)


func isPawnCheckingKing(piece: String, pieceCoords: Vector2i) -> Array[Vector2i]:
	var direction: Vector2i = get_pawn_direction(piece)
	var diagonal_move := pawn_attack_moves(piece, direction + pieceCoords)
	
	if not diagonal_move.is_empty():
		for piece_coord in diagonal_move:
			if is_piece_king(piece_coord):
				diagonal_move.append(pieceCoords)
				return diagonal_move
			else: return []
		return []
	else:
		return []


func isRookCheckingKing(piece: String, pieceCoords: Vector2i) -> Array[Vector2i]:
	var temp_attacking_coords: Array[Vector2i] = []
	for direction in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		temp_attacking_coords = [pieceCoords]
		var target_position = pieceCoords + direction
		while isCoordInBoard(target_position) and not is_cell_occupied(target_position):
			temp_attacking_coords.append(target_position)
			target_position += direction
	
		if isCoordInBoard(target_position) and isPieceDifferent(piece, board[target_position]) and is_piece_king(target_position):
			return temp_attacking_coords
	return []


func isBishopCheckingKing(piece: String, pieceCoords: Vector2i) -> Array[Vector2i]:
	var temp_attacking_coords: Array[Vector2i] = []
	for direction in [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1)]:
		temp_attacking_coords = [pieceCoords]
		var target_position = pieceCoords + direction
		while isCoordInBoard(target_position) and not is_cell_occupied(target_position):
			temp_attacking_coords.append(target_position)
			target_position += direction
		
		if isCoordInBoard(target_position) and isPieceDifferent(piece, board[target_position]) and is_piece_king(target_position):
			return temp_attacking_coords
	return []


func isKnightCheckingKing(piece: String, pieceCoords: Vector2i) -> Array[Vector2i]:
	var directions := [
		Vector2i(2, 1), Vector2i(2, -1), 
		Vector2i(-2, 1), Vector2i(-2, -1), 
		Vector2i(1, 2), Vector2i(1, -2), 
		Vector2i(-1, 2), Vector2i(-1, -2)
	]
	
	for dir in directions:
		var target_position = pieceCoords + dir
		if not isCoordInBoard(target_position): continue
		
		if is_cell_occupied(target_position) and isPieceDifferent(piece, board[target_position]) and is_piece_king(target_position):
			return [target_position]
	return []


func isKingInCheck():
	var temp_attacking_coords: Array[Vector2i] = []
	
	for coords in board:
		if not is_cell_occupied(coords) or is_piece_king(coords) or getPieceColor(board[coords]) == activePlayer: continue
		
		var check_coords: Array[Vector2i] = is_piece_checking_king(coords)
		
		if check_coords.is_empty(): continue
		
		temp_attacking_coords.append_array(check_coords)
		
		var king_symbol = 'k' if activePlayer == PLAYER.BLACK else 'K'
		
		kingChecked = king_symbol
		set_cell(LAYERS["highlight"], board.find_key(king_symbol), SOURCE_ID["board_tiles"], Vector2i(6, 0))
	
	attacking_coords.append_array(temp_attacking_coords)
	if temp_attacking_coords.is_empty():
		kingChecked = ''
	else: is_check_mate()

func pawn_attack_moves(piece: String, move_dir: Vector2i) -> Array[Vector2i]:
	var possible_moves: Array[Vector2i] = []
	
	for coord in [move_dir + Vector2i.LEFT, move_dir + Vector2i.RIGHT]:
		if isCoordInBoard(coord) and is_cell_occupied(coord) and isPieceDifferent(piece, board[coord]):
			possible_moves.append(coord)
	
	return possible_moves


func is_check_mate() -> void:
	var isCheckMate : = true
	for coords in board:
		if not is_cell_occupied(coords) or isPieceDifferent(board[coords], kingChecked): continue
		
		var game_not_over
		var piece: String = board[coords]
		game_not_over = call(get_piece_type(piece) + "_legal_moves", piece, coords, false)
		if not game_not_over.is_empty():
			isCheckMate = false
			break
	
	if isCheckMate: print("It's a checkmate")


func is_move_safe(piece: String, coord: Vector2i) -> void:
	var temp_board := board.duplicate()
	var temp_legal_moves := legal_moves.duplicate()
	
	for move_pos in legal_moves:
		move_piece_on_board(coord, move_pos, board)
		for coords in board:
			if not is_cell_occupied(coords) or is_piece_king(coords) or getPieceColor(board[coords]) == activePlayer: continue
			var check_coords: = is_piece_checking_king(coords)
	
			if not check_coords.is_empty():
				temp_legal_moves.remove_at(temp_legal_moves.find(move_pos))
		move_piece_on_board(move_pos, coord, board)
		board = temp_board
	legal_moves = temp_legal_moves


func get_piece_type(piece: String) -> String:
	if piece == 'p' or piece == 'P': return "pawn"
	elif piece == 'r' or piece == 'R': return "rook"
	elif piece == 'n' or piece == 'N': return "knight"
	elif piece == 'b' or piece == 'B': return "bishop"
	elif piece == 'k' or piece == 'K': return "king"
	elif piece == 'q' or piece == 'Q': return "queen"
	else: return ""


func is_piece_checking_king(pieceCoords) -> Array[Vector2i]:
	var piece: String = board[pieceCoords]
	
	if piece == 'p' or piece == 'P': return isPawnCheckingKing(piece, pieceCoords)
	elif piece == 'r' or piece == 'R': return isRookCheckingKing(piece, pieceCoords)
	elif piece == 'n' or piece == 'N': return isKnightCheckingKing(piece, pieceCoords)
	elif piece == 'b' or piece == 'B': return isBishopCheckingKing(piece, pieceCoords)
	elif piece == 'q' or piece == 'Q': return isBishopCheckingKing(piece, pieceCoords) + isRookCheckingKing(piece, pieceCoords)
	else: return []


func is_cell_occupied(coords: Vector2i) -> bool: return board[coords] != null

func isCoordInBoard(coords: Vector2i): return coords in board

func is_piece_king(coords: Vector2i) -> bool: return board[coords] == 'k' or board[coords] == 'K'

func isPieceDifferent(piece1: String, piece2: String) -> bool: return not getPieceColor(piece1) == getPieceColor(piece2)

func getPieceColor(piece: String) -> PLAYER: return PLAYER.BLACK if piece in CHESS_PIECE else PLAYER.WHITE

func get_pawn_direction(piece: String) -> Vector2i: return Vector2i.UP if piece == 'P' else Vector2i.DOWN
