-- 记住每个人的流速和偏移。ServerScriptService 里的 Script。
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local store = DataStoreService:GetDataStore("Settings")
local remote = Instance.new("RemoteFunction")
remote.Name = "Settings"
remote.OnServerInvoke = function(player, speed, offset)
	if speed == nil then
		return store:GetAsync(player.UserId)
	end
	if type(speed) == "number" and type(offset) == "number" then
		store:SetAsync(player.UserId, { speed = math.clamp(speed, 3, 12), offset = math.clamp(offset, -200, 200) })
	end
end
remote.Parent = ReplicatedStorage:WaitForChild("Ring")
