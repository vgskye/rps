-- rps.lua --

math.randomseed(os.time())
local function printf(f, ...)
	print(string.format(f, ...))
end

ROCK, PAPER, SCISSORS = 1, 2, 3
LOST, TIE, WON = 0, .5, 1
BEATS = {PAPER, SCISSORS, ROCK}

local BANNED = {
	--rando_bot = true,
	rock_bot = true,
	paper_bot = true,
	scissor_bot = true,
}

local function load_bots()
	local bots = {}
	local handle = assert(io.popen[[ls bots/*_bot.lua]])
	for file in handle:lines() do
		local name = file:match"([^/]+_bot)%.lua"
		if name and not BANNED[name] then
			local bot_path = "bots."..name
			local ok, bot_data = pcall(require, bot_path)
			if ok and type(bot_data) == "table" then
				table.insert(bots, {
                    ident = name,
					name = bot_data.name,
					play = bot_data.func
				})
			else
				print("Failed to load bot from:", file)
			end
		end
	end
	handle:close()
	return bots
end

local function add_move(moves, me, opp)
	if me == opp then
		moves[#moves+1] = {me = me, opp = opp, outcome = TIE}
	elseif me == BEATS[opp] then
		moves[#moves+1] = {me = me, opp = opp, outcome = WON}
	else
		moves[#moves+1] = {me = me, opp = opp, outcome = LOST}
	end
	if #moves > 64 then table.remove(moves, 1) end
end

local function match(botA, botB, rounds)
	local movesA, movesB = {}, {}
	local scoreA, scoreB = 0, 0
    local botA_wins = 0
    local botA_draws = 0
    local botA_loses = 0
    local botB_wins = 0
    local botB_draws = 0
    local botB_loses = 0
	for _ = 1, rounds do
		local mA = botA.play(movesA)
		local mB = botB.play(movesB)
		add_move(movesA, mA, mB)
		add_move(movesB, mB, mA)
		if mA == mB then
			botA_draws = botA_draws + 1
			botB_draws = botB_draws + 1
			scoreA = scoreA + 0.5
			scoreB = scoreB + 0.5
		elseif mA == BEATS[mB] then
			botA_wins = botA_wins + 1
			botB_loses = botB_loses + 1
			scoreA = scoreA + 1
		else
			botA_loses = botA_loses + 1
			botB_wins = botB_wins + 1
			scoreB = scoreB + 1
		end
	end
    printf("%s;%s;%f;%d;%d;%d", botA.ident, botB.ident, scoreA / rounds, botA_wins, botA_draws, botA_loses)
    printf("%s;%s;%f;%d;%d;%d", botB.ident, botA.ident, scoreB / rounds, botB_wins, botB_draws, botB_loses)
	return ((scoreA / rounds) * 2) - 1
end

local function tournament(bots, rounds)
	for j, botA in ipairs(bots) do
		for k, botB in ipairs(bots) do
            if j > k then
			    match(botA, botB, rounds)
            end
		end
	end
end

local function main()
	local bots = load_bots()

    local ROUNDS = tonumber(arg[1])
    local ITERATIONS = tonumber(arg[2])

	for i = 1, ITERATIONS do
        printf(";STARTITER;%d", i)
		tournament(bots, ROUNDS)
        printf(";FINISHITER;%d", i)
        io.flush()
	end
end

main()
