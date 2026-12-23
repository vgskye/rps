-- rps.lua --

math.randomseed(os.time())
local function printf(f, ...)
	print(string.format(f, ...))
end

ROCK, PAPER, SCISSORS = 1, 2, 3
LOST, TIE, WON = 0, .5, 1
BEATS = {PAPER, SCISSORS, ROCK}

local ITERATIONS = 2 ^ 7
local ROUNDS = 2 ^ 12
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
					name = bot_data.name,
					play = bot_data.func,
					glicko_rating = 1500,
					glicko_deviation = 350,
					glicko_sigma = 0.06,
					glicko_queued_games = {},
					loses = 0,
					draws = 0,
					wins = 0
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

local function glicko_update(players)
	local function glicko_g(phi)
		return 1 / math.sqrt(1+((3*(phi^2))/(math.pi ^ 2)))
	end

	local function glicko_e(mu, mu_j, phi_j)
		return 1 / (1+math.exp(-glicko_g(phi_j)*(mu - mu_j)))
	end

	local pending = {}

	for _, player in pairs(players) do
		local p_mu = (player.glicko_rating - 1500) / 173.7178
		local p_phi = player.glicko_deviation / 173.7178
		
		local v = 0
		local delta = 0
		for _, game in pairs(player.glicko_queued_games) do
			local opponent = game.opponent
			local score = game.score
			local o_mu = (opponent.glicko_rating - 1500) / 173.7178
			local o_phi = opponent.glicko_deviation / 173.7178
			v = v + ((glicko_g(o_phi) ^ 2)*glicko_e(p_mu, o_mu, o_phi)*(1-glicko_e(p_mu, o_mu, o_phi)))
			delta = delta + glicko_g(o_phi)*(score - glicko_e(p_mu, o_mu, o_phi))
		end
		v = 1 / v
		delta = v * delta
		local a = math.log(player.glicko_sigma ^ 2)

		local function glicko_f(x)
			return ((math.exp(x) * ((delta ^ 2) - (p_phi ^ 2) - v - math.exp(x))) / (2 * (((p_phi ^ 2) + v + math.exp(x)) ^ 2))) - ((x - a)/((2 * math.pi) ^ 2))
		end

		local A = a
		local B = nil
		if (delta ^ 2) > ((p_phi ^ 2) + v) then
			B = math.log((delta ^ 2) - (p_phi^2) - v)
		else
			local k = 1
			while glicko_f(a - (k * 2 * math.pi)) < 0 do
				k = k + 1
			end
			B = a - (k * 2 * math.pi)
		end
		local f_A = glicko_f(A)
		local f_B = glicko_f(B)
		while math.abs(B - A) > 0.000001 do
			local C = A + (((A - B) * f_A) / (f_B - f_A))
			local f_C = glicko_f(C)
			if f_C * f_B <= 0 then
				A = B
				f_A = f_B
			else
				f_A = f_A / 2
			end
			B = C
			f_B = f_C
		end
		local sigma_prime = math.exp(A / 2)
		local phi_star = math.sqrt((p_phi ^ 2) + (sigma_prime ^ 2))
		local phi_prime = 1 / math.sqrt((1 / (phi_star ^ 2)) + (1 / v))
		local mu_prime = 0
		for _, game in pairs(player.glicko_queued_games) do
			local opponent = game.opponent
			local score = game.score
			local o_mu = (opponent.glicko_rating - 1500) / 173.7178
			local o_phi = opponent.glicko_deviation / 173.7178
			mu_prime = delta + glicko_g(o_phi)*(score - glicko_e(p_mu, o_mu, o_phi))
		end
		mu_prime = p_mu + ((phi_prime ^ 2) * mu_prime)

		local r_prime = (173.7178 * mu_prime) + 1500
		local rd_prime = 173.7178 * phi_prime
		pending[player] = {
			glicko_rating = r_prime,
			glicko_deviation = rd_prime,
			glicko_sigma = sigma_prime,
		}
	end

	for player, updated in pairs(pending) do
		player.glicko_queued_games = {}
		player.glicko_rating = updated.glicko_rating
		player.glicko_deviation = updated.glicko_deviation
		player.glicko_sigma = updated.glicko_sigma
	end
end

local function glicko_queue_update(player, opponent, score)
	player.glicko_queued_games[#player.glicko_queued_games+1] = {
		opponent = opponent,
		score = score,
	}
end

local function match(botA, botB, rounds)
	local movesA, movesB = {}, {}
	local scoreA, scoreB = 0, 0
	for _ = 1, rounds do
		local mA = botA.play(movesA)
		local mB = botB.play(movesB)
		add_move(movesA, mA, mB)
		add_move(movesB, mB, mA)
		if mA == mB then
			botA.draws = botA.draws + 1
			botB.draws = botB.draws + 1
			scoreA = scoreA + 0.5
			scoreB = scoreB + 0.5
		elseif mA == BEATS[mB] then
			botA.wins = botA.wins + 1
			botB.loses = botB.loses + 1
			scoreA = scoreA + 1
		else
			botA.loses = botA.loses + 1
			botB.wins = botB.wins + 1
			scoreB = scoreB + 1
		end
	end
	glicko_queue_update(botA, botB, scoreA / rounds)
	glicko_queue_update(botB, botA, scoreB / rounds)
	return ((scoreA / rounds) * 2) - 1
end

local function tournament(bots, rounds)
	local file = assert(io.open("results.csv", "w+"))
	file:write"BOTS,"
	for _, botA in ipairs(bots) do
		file:write(botA.name, ",")
	end
	file:write"\n"
	for _, botA in ipairs(bots) do
		file:write(botA.name, ",")
		for _, botB in ipairs(bots) do
			file:write(match(botA, botB, rounds), ",")
		end
		file:write"\n"
	end
	file:close()
	glicko_update(bots)
end

local function main()
	local bots = load_bots()

	for i = 1, ITERATIONS do
		io.write(string.format("\rIteration %4d/%4d", i, ITERATIONS))
		io.flush()
		tournament(bots, ROUNDS)
	end
	print()
	table.sort(bots, function(a, b)
		if arg[1] == "w" then
			return a.wins > b.wins
		elseif arg[1] == "d" then
			return a.draws > b.draws
		elseif arg[1] == "l" then
			return a.loses > b.loses
		elseif arg[1] == "wdl" then
			return (a.wins + (a.draws * 0.5)) > (b.wins + (b.draws * 0.5))
		end
		return a.glicko_rating > b.glicko_rating
	end)

	printf("Tournament with %d bots, %d rounds per match, %d iterations", #bots, ROUNDS, ITERATIONS)
	printf("%-15s | %8s | %8s | %8s | %10s",
		"Bot", "WINS", "DRAWS", "LOSES", "GLICKO")
	print(
		string.rep("-", 15).."-+-"..
		string.rep("-", 8).."-+-"..
		string.rep("-", 8).."-+-"..
		string.rep("-", 8).."-+-"..
		string.rep("-", 10))
	for _, bot in ipairs(bots) do
		printf("%-15s | %8d | %8d | %8d | %5d ± %d",
			bot.name, bot.wins, bot.draws, bot.loses, bot.glicko_rating, bot.glicko_deviation)
	end
end

main()
