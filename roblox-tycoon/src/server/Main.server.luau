local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

type Plot = {
	model: Model,
	owner: Player?,
	level: number,
	spawnPosition: Vector3,
	coinStart: Vector3,
	coinEnd: Vector3,
	prompt: ProximityPrompt,
	label: TextLabel,
}

local plotsFolder = Instance.new("Folder")
plotsFolder.Name = "Plots"
plotsFolder.Parent = Workspace

local function makePart(name: string, size: Vector3, position: Vector3, color: Color3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Position = position
	part.Color = color
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function upgradeCost(level: number): number
	return math.floor(Config.UPGRADE_BASE_COST * Config.UPGRADE_GROWTH ^ (level - 1))
end

local function getCash(player: Player): IntValue?
	local leaderstats = player:FindFirstChild("leaderstats")
	if not leaderstats then
		return nil
	end
	local cash = leaderstats:FindFirstChild("Cash")
	if cash and cash:IsA("IntValue") then
		return cash
	end
	return nil
end

local function addCash(player: Player, amount: number)
	local cash = getCash(player)
	if cash then
		cash.Value += amount
	end
end

local function refreshPlot(plot: Plot)
	plot.prompt.ActionText = string.format("Upgrade for $%d", upgradeCost(plot.level))
	plot.prompt.ObjectText = string.format("Coin value: %d", plot.level)
	plot.label.Text = if plot.owner then `{plot.owner.Name}'s Tycoon` else "Unclaimed"
end

local function buildPlot(index: number): Plot
	local size = Config.PLOT_SIZE
	local origin = Vector3.new((index - 1) * Config.PLOT_SPACING, 0.5, 0)
	local beltStartZ = -size / 2 + 8
	local beltEndZ = size / 2 - 7
	local collectorZ = size / 2 - 4

	local model = Instance.new("Model")
	model.Name = `Plot{index}`
	model.Parent = plotsFolder

	makePart("Floor", Vector3.new(size, 1, size), origin, Color3.fromRGB(106, 140, 96), model)

	local beltLength = beltEndZ - beltStartZ
	makePart(
		"Belt",
		Vector3.new(8, 1, beltLength),
		origin + Vector3.new(0, 1, (beltStartZ + beltEndZ) / 2),
		Color3.fromRGB(60, 60, 66),
		model
	)

	makePart(
		"Dropper",
		Vector3.new(6, 4, 6),
		origin + Vector3.new(0, 2.5, beltStartZ - 4),
		Color3.fromRGB(99, 90, 130),
		model
	)

	makePart(
		"Collector",
		Vector3.new(10, 1, 6),
		origin + Vector3.new(0, 1, collectorZ),
		Color3.fromRGB(255, 200, 40),
		model
	)

	local button = makePart(
		"UpgradeButton",
		Vector3.new(4, 1, 4),
		origin + Vector3.new(14, 1, -size / 2 + 6),
		Color3.fromRGB(80, 170, 255),
		model
	)
	local prompt = Instance.new("ProximityPrompt")
	prompt.MaxActivationDistance = 8
	prompt.HoldDuration = 0.3
	prompt.Parent = button

	local sign = makePart(
		"Sign",
		Vector3.new(14, 3, 1),
		origin + Vector3.new(0, 4, -size / 2 - 1),
		Color3.fromRGB(40, 40, 40),
		model
	)
	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(240, 60)
	billboard.StudsOffset = Vector3.new(0, 2, 0)
	billboard.AlwaysOnTop = true
	billboard.Adornee = sign
	billboard.Parent = sign
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Parent = billboard

	local plot: Plot = {
		model = model,
		owner = nil,
		level = 1,
		spawnPosition = origin + Vector3.new(-12, 3, 0),
		coinStart = origin + Vector3.new(0, 2.5, beltStartZ),
		coinEnd = origin + Vector3.new(0, 2.5, collectorZ),
		prompt = prompt,
		label = label,
	}

	prompt.Triggered:Connect(function(player: Player)
		if plot.owner ~= player then
			return
		end
		local cost = upgradeCost(plot.level)
		local cash = getCash(player)
		if not cash or cash.Value < cost then
			return
		end
		cash.Value -= cost
		plot.level += 1
		refreshPlot(plot)
	end)

	refreshPlot(plot)
	return plot
end

local plots: { Plot } = {}
for index = 1, Config.PLOT_COUNT do
	table.insert(plots, buildPlot(index))
end

local function spawnCoin(plot: Plot)
	local coin = Instance.new("Part")
	coin.Name = "Coin"
	coin.Shape = Enum.PartType.Ball
	coin.Size = Vector3.new(2, 2, 2)
	coin.Color = Color3.fromRGB(255, 200, 40)
	coin.Material = Enum.Material.Neon
	coin.Anchored = true
	coin.CanCollide = false
	coin.CanTouch = false
	coin.CanQuery = false
	coin.CastShadow = false
	coin.Position = plot.coinStart
	coin.Parent = plot.model

	local value = plot.level
	local tween = TweenService:Create(
		coin,
		TweenInfo.new(Config.COIN_TRAVEL_TIME, Enum.EasingStyle.Linear),
		{ Position = plot.coinEnd }
	)
	tween.Completed:Connect(function(playbackState)
		coin:Destroy()
		if playbackState == Enum.PlaybackState.Completed and plot.owner then
			addCash(plot.owner, value)
		end
	end)
	tween:Play()
end

task.spawn(function()
	while true do
		task.wait(Config.DROP_INTERVAL)
		for _, plot in plots do
			if plot.owner then
				spawnCoin(plot)
			end
		end
	end
end)

local function claimPlot(player: Player): Plot?
	for _, plot in plots do
		if not plot.owner then
			plot.owner = player
			refreshPlot(plot)
			return plot
		end
	end
	return nil
end

local function releasePlot(plot: Plot)
	plot.owner = nil
	plot.level = 1
	refreshPlot(plot)
end

local function teleportToPlot(player: Player, plot: Plot)
	local function placeCharacter(character: Model)
		if character:WaitForChild("HumanoidRootPart", 10) then
			character:PivotTo(CFrame.new(plot.spawnPosition))
		end
	end
	if player.Character then
		task.spawn(placeCharacter, player.Character)
	end
	player.CharacterAdded:Connect(placeCharacter)
end

local function onPlayerAdded(player: Player)
	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"
	leaderstats.Parent = player

	local cash = Instance.new("IntValue")
	cash.Name = "Cash"
	cash.Value = Config.START_CASH
	cash.Parent = leaderstats

	local plot = claimPlot(player)
	if not plot then
		warn(`No free plot for {player.Name}`)
		return
	end
	teleportToPlot(player, plot)
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	onPlayerAdded(player)
end

Players.PlayerRemoving:Connect(function(player: Player)
	for _, plot in plots do
		if plot.owner == player then
			releasePlot(plot)
		end
	end
end)
