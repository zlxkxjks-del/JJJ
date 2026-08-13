-- ==============================================================================
-- MM2 BOT (BETA) - FAST VISION, ULTRA-RESPONSIVE EVASION & SMOOTH CAMERA
-- Target: Murder Mystery 2
-- Full Production Build - Complete Uncut Source
-- ==============================================================================

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CoreGui = game:GetService("CoreGui")
local UserInputService = game:GetService("UserInputService")
local PathfindingService = game:GetService("PathfindingService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local TweenService = game:GetService("TweenService")

local VirtualUser
pcall(function()
    VirtualUser = game:GetService("VirtualUser")
end)

local LocalPlayer = Players.LocalPlayer
local Camera = Workspace.CurrentCamera

--------------------------------------------------------------------------------
-- GLOBAL CONTROL STATE & NEURAL MEMORY ENGINE
--------------------------------------------------------------------------------
local AI_ENABLED = false
local ESP_ENABLED = true
local SILENT_AIM = true
local HUMANIZER_ENABLED = true
local EMOTES_ENABLED = true
local CAMERA_LOCK = true
local STEALTH_MODE = true
local NEURAL_EVASION = true
local AUTO_STRAFE = true
local WALL_AVOIDANCE = true
local KNIFE_DODGE = true 
local VISUALIZER_ENABLED = true
local MATRIX_SCANNER = true
local WATER_EXIT = true
local PARKOUR_LEARNING = true
local IS_MINIMIZED = false

local currentTargetPos = nil
local isTargetCoin = false
local currentTargetObject = nil
local lastCheckPos = Vector3.zero
local stuckCheckTimer = 0
local wanderTimer = 0
local lastEmoteTime = 0
local lastShootTime = 0
local lastThrowTime = 0
local jumpCooldown = 0
local currentEmoteTrack = nil
local lastEmoteIndex = 0
local currentJukeOffset = Vector3.zero
local mapScanTimer = 0
local matrixScanAngle = 0

-- Movement & Camera Smoothing State
local smoothedMoveDir = Vector3.zero
local cameraLookTarget = nil
local smoothedCameraLook = Vector3.zero
local isCameraOverridden = false

-- Memory Systems
local ignoredCoinsMemory = {}
local targetLastVelocity = {}
local cachedWaypoints = {}
local currentWaypointIndex = 1
local lastPathTarget = Vector3.zero

-- Lobby State Machine
local lobbyAction = "WANDER"
local lobbyActionTimer = 0
local lobbyTargetPlayer = nil

-- MM2 Native Emotes & Fallback Animations
local MM2_EMOTES = {"dance", "dance2", "zen", "floss", "dab", "ninja", "zombie", "slash"}
local FALLBACK_ANIMATIONS = {
    "rbxassetid://507771019",
    "rbxassetid://507772104",
    "rbxassetid://507776043",
    "rbxassetid://33379665"
}

-- Advanced Memory & Learning Data
local MapHotspots = {} 
local PlayerPatterns = {} 
local wasDeadLastFrame = false
local defaultFOV = Camera.FieldOfView

-- Dynamic Responsive Hysteresis State
local EscapeState = {
    CurrentNode = nil,
    NodeSetTime = 0,
    HysteresisDuration = 0.25, -- Ultra fast refresh for instant evasion
    LastMurdererPos = Vector3.zero
}

-- Peek & Bait Controller
local PeekState = {
    IsPeeking = false,
    PeekStage = "NONE",
    TargetHrp = nil,
    CoverPos = nil,
    PeekPos = nil,
    Timer = 0
}

-- Player Spatial Memory Engine
local ParkourMemory = {
    LearnedNodes = {},
    LastPlayerPositions = {},
    LastObservationTime = 0
}

-- Neural Brain & Map Intelligence State
local BrainState = {
    CurrentMapName = "None (Lobby)",
    CurrentMapModel = nil,
    ThreatLevel = 0,
    CoverNodes = {},
    WallNodes = {},
    ChokePoints = {},
    LastAction = "INITIALIZING",
    IsCornered = false,
    IsSwimming = false,
    CurrentStrategy = "FARM",
    CurrentTargetPriority = "SAFE",
    AvoidanceVector = Vector3.zero,
    BestOpenVisionDir = Vector3.zero,
    VisionOpennessScore = 1.0,
    CoinsCollected = 0,
    MaxCoins = 10,
    MurdererDistance = 999
}

--------------------------------------------------------------------------------
-- HELPER FUNCTIONS & MEMORY MANAGEMENT
--------------------------------------------------------------------------------
local function getCharacter()
    local char = LocalPlayer.Character
    if char and char:FindFirstChild("HumanoidRootPart") and char:FindFirstChild("Humanoid") then
        if char.Humanoid.Health > 0 then
            return char, char.HumanoidRootPart, char.Humanoid
        end
    end
    return nil, nil, nil
end

local function getDistance(posA, posB)
    return (posA - posB).Magnitude
end

local function safeGetGuiParent()
    local success, res = pcall(function()
        if gethui then return gethui() end
        return CoreGui
    end)
    if success and res then return res end
    return LocalPlayer:WaitForChild("PlayerGui")
end

local function logDeathPosition(pos)
    local roundedPos = Vector3.new(math.floor(pos.X/10)*10, math.floor(pos.Y/10)*10, math.floor(pos.Z/10)*10)
    MapHotspots[roundedPos] = (MapHotspots[roundedPos] or 0) - 100
    if #MapHotspots > 50 then MapHotspots = {} end
end

local function drawDebugTracer(startPos, endPos, color)
    if not VISUALIZER_ENABLED then return end
    task.spawn(function()
        local part = Instance.new("Part")
        part.Name = "MM2_Tracer"
        part.Anchored = true
        part.CanCollide = false
        part.Material = Enum.Material.Neon
        part.Color = color
        part.Transparency = 0.35
        local dist = (startPos - endPos).Magnitude
        part.Size = Vector3.new(0.08, 0.08, dist)
        part.CFrame = CFrame.lookAt(startPos, endPos) * CFrame.new(0, 0, -dist / 2)
        part.Parent = Workspace
        game:GetService("Debris"):AddItem(part, 0.06)
    end)
end

local function drawVisionNode(pos, color, size)
    if not VISUALIZER_ENABLED then return end
    task.spawn(function()
        local part = Instance.new("Part")
        part.Name = "MM2_VisionNode"
        part.Shape = Enum.PartType.Ball
        part.Anchored = true
        part.CanCollide = false
        part.Material = Enum.Material.Neon
        part.Color = color
        part.Transparency = 0.3
        part.Size = Vector3.new(size or 0.6, size or 0.6, size or 0.6)
        part.Position = pos
        part.Parent = Workspace
        game:GetService("Debris"):AddItem(part, 0.06)
    end)
end

--------------------------------------------------------------------------------
-- HIGH-PRECISION SMOOTH CAMERA ENGINE (FIXED FREEZE, FLYAWAY & STUTTER)
--------------------------------------------------------------------------------
RunService.RenderStepped:Connect(function(dt)
    local char, hrp, _ = getCharacter()

    -- Release camera control if AI or CAMERA_LOCK is disabled
    if not AI_ENABLED or not CAMERA_LOCK or not Camera or not hrp then
        if isCameraOverridden then
            Camera.CameraType = Enum.CameraType.Custom
            isCameraOverridden = false
        end
        return
    end

    -- Switch to Scriptable mode to prevent built-in Roblox camera fights
    if Camera.CameraType ~= Enum.CameraType.Scriptable then
        Camera.CameraType = Enum.CameraType.Scriptable
        isCameraOverridden = true
    end

    local targetLook = cameraLookTarget
    if not targetLook then
        local vel = hrp.AssemblyLinearVelocity
        local horizVel = Vector3.new(vel.X, 0, vel.Z)
        if horizVel.Magnitude > 1.0 then
            targetLook = hrp.Position + horizVel.Unit * 15
        else
            targetLook = hrp.Position + hrp.CFrame.LookVector * 15
        end
    end

    -- Smooth target look interpolation
    if smoothedCameraLook == Vector3.zero then
        smoothedCameraLook = targetLook
    else
        smoothedCameraLook = smoothedCameraLook:Lerp(targetLook, math.clamp(dt * 8, 0.05, 0.3))
    end

    local lookDir = (smoothedCameraLook - hrp.Position)
    if lookDir.Magnitude < 0.1 then
        lookDir = hrp.CFrame.LookVector
    else
        lookDir = Vector3.new(lookDir.X, 0, lookDir.Z).Unit
    end

    -- Calculate camera follow position behind player character
    local desiredCamPos = hrp.Position - (lookDir * 13) + Vector3.new(0, 4.5, 0)
    local desiredLookAt = hrp.Position + Vector3.new(0, 1.2, 0)

    -- Raycast to prevent camera clipping into walls
    local rayParams = RaycastParams.new()
    rayParams.FilterDescendantsInstances = {char}
    rayParams.FilterType = Enum.RaycastFilterType.Exclude
    rayParams.IgnoreWater = true

    local camRay = Workspace:Raycast(hrp.Position + Vector3.new(0, 1.5, 0), (desiredCamPos - (hrp.Position + Vector3.new(0, 1.5, 0))), rayParams)
    if camRay then
        desiredCamPos = camRay.Position + camRay.Normal * 0.4
    end

    local targetCFrame = CFrame.lookAt(desiredCamPos, desiredLookAt)
    Camera.CFrame = Camera.CFrame:Lerp(targetCFrame, math.clamp(dt * 10, 0.05, 0.35))
end)

local function updateCameraTarget(focusPos)
    cameraLookTarget = focusPos
end

--------------------------------------------------------------------------------
-- PLAYER PARKOUR & MANEUVER OBSERVATION ENGINE
--------------------------------------------------------------------------------
local function observePlayerMovements()
    if not PARKOUR_LEARNING or os.clock() - ParkourMemory.LastObservationTime < 0.25 then return end
    ParkourMemory.LastObservationTime = os.clock()

    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer and player.Character and player.Character:FindFirstChild("HumanoidRootPart") then
            local pChar = player.Character
            local pHrp = pChar.HumanoidRootPart
            local pHum = pChar:FindFirstChild("Humanoid")
            local pName = player.Name

            if pHum and pHum.Health > 0 then
                local currentPos = pHrp.Position
                local lastPos = ParkourMemory.LastPlayerPositions[pName]

                if lastPos then
                    local deltaY = currentPos.Y - lastPos.Y
                    local horizDist = (Vector3.new(currentPos.X, 0, currentPos.Z) - Vector3.new(lastPos.X, 0, lastPos.Z)).Magnitude

                    if deltaY > 3.2 and horizDist > 2.0 then
                        local isAlreadyKnown = false
                        for _, node in ipairs(ParkourMemory.LearnedNodes) do
                            if (node.Position - currentPos).Magnitude < 6 then
                                node.Score = node.Score + 1
                                isAlreadyKnown = true
                                break
                            end
                        end

                        if not isAlreadyKnown and #ParkourMemory.LearnedNodes < 40 then
                            table.insert(ParkourMemory.LearnedNodes, {
                                Position = currentPos,
                                Type = "PARKOUR_LEAP",
                                Score = 1,
                                AddedTime = os.clock()
                            })
                            if VISUALIZER_ENABLED then
                                drawVisionNode(currentPos, Color3.fromRGB(255, 255, 0), 1.2)
                            end
                        end
                    end
                end
                ParkourMemory.LastPlayerPositions[pName] = currentPos
            end
        end
    end
end

--------------------------------------------------------------------------------
-- LEDGE & VOID DETECTION
--------------------------------------------------------------------------------
local function checkLedgeAndVoid(hrp, moveDir)
    if moveDir.Magnitude < 0.1 then return false end
    local rayParams = RaycastParams.new()
    local char, _, _ = getCharacter()
    if char then rayParams.FilterDescendantsInstances = {char} end
    rayParams.FilterType = Enum.RaycastFilterType.Exclude
    rayParams.IgnoreWater = true

    local probePos = hrp.Position + (moveDir.Unit * 3.5)
    local floorRay = Workspace:Raycast(probePos, Vector3.new(0, -12, 0), rayParams)

    if not floorRay or not floorRay.Instance or not floorRay.Instance.CanCollide then
        return true
    end
    return false
end

--------------------------------------------------------------------------------
-- RE-ENGINEERED MULTI-HEIGHT 3D LIDAR MATRIX SCANNER
--------------------------------------------------------------------------------
local function runMatrixScanner(hrp)
    if not MATRIX_SCANNER then return end
    
    matrixScanAngle = (matrixScanAngle + 24) % 360
    local rayParams = RaycastParams.new()
    local char, _, _ = getCharacter()
    if char then rayParams.FilterDescendantsInstances = {char} end
    rayParams.FilterType = Enum.RaycastFilterType.Exclude
    rayParams.IgnoreWater = true

    local scanRadius = 35
    local anglesCount = 12
    local maxDistDir = hrp.CFrame.LookVector
    local maxDistanceFound = -1

    local pitchAngles = {-20, 0, 20}
    local originHeights = {-1.2, 0.5}

    for i = 1, anglesCount do
        local angleRad = math.rad((i * (360 / anglesCount)) + matrixScanAngle)
        local baseDir = Vector3.new(math.cos(angleRad), 0, math.sin(angleRad)).Unit
        
        local totalHitDist = 0
        local hitPos = nil
        local obstacleHit = false
        local lowFenceDetected = false

        for _, hOffset in ipairs(originHeights) do
            for _, pitch in ipairs(pitchAngles) do
                local pitchRad = math.rad(pitch)
                local scanDir = (CFrame.Angles(pitchRad, 0, 0) * CFrame.new(baseDir)).Position.Unit
                local origin = hrp.Position + Vector3.new(0, hOffset, 0)
                
                local hit = Workspace:Raycast(origin, scanDir * scanRadius, rayParams)

                if hit and hit.Instance and hit.Instance.CanCollide and not hit.Instance.Name:lower():find("coin") then
                    obstacleHit = true
                    local dist = (hit.Position - origin).Magnitude
                    totalHitDist = totalHitDist + dist
                    hitPos = hit.Position

                    if hOffset <= -0.8 and dist < 3.8 then
                        lowFenceDetected = true
                    end
                else
                    totalHitDist = totalHitDist + scanRadius
                end
            end
        end

        local avgDist = totalHitDist / (#originHeights * #pitchAngles)

        if avgDist > maxDistanceFound then
            maxDistanceFound = avgDist
            maxDistDir = baseDir
        end

        if lowFenceDetected and i == 1 then
            local _, _, humanoid = getCharacter()
            if humanoid and os.clock() - jumpCooldown > 0.5 then
                humanoid.Jump = true
                jumpCooldown = os.clock()
            end
        end

        if VISUALIZER_ENABLED and i % 4 == 0 then
            local endPoint = hitPos or (hrp.Position + baseDir * scanRadius)
            local rayColor = obstacleHit and Color3.fromRGB(255, 60, 60) or Color3.fromRGB(0, 255, 180)
            drawDebugTracer(hrp.Position, endPoint, rayColor)
        end
    end

    BrainState.BestOpenVisionDir = maxDistDir
    BrainState.VisionOpennessScore = math.clamp(maxDistanceFound / scanRadius, 0.1, 1.0)
end

--------------------------------------------------------------------------------
-- WATER & SWIMMING RECOVERY ENGINE
--------------------------------------------------------------------------------
local function findNearestShore(rootPos)
    local scanAngles = {0, 45, 90, 135, 180, 225, 270, 315}
    local scanDistance = 25
    local raycastParams = RaycastParams.new()
    local char, _, _ = getCharacter()
    if char then raycastParams.FilterDescendantsInstances = {char} end
    raycastParams.FilterType = Enum.RaycastFilterType.Exclude
    raycastParams.IgnoreWater = false

    local bestShorePos = nil
    local minDist = math.huge

    for _, angle in ipairs(scanAngles) do
        local rad = math.rad(angle)
        local dir = Vector3.new(math.cos(rad), 0.5, math.sin(rad)).Unit * scanDistance
        local result = Workspace:Raycast(rootPos, dir, raycastParams)

        if result and result.Material ~= Enum.Material.Water then
            local dist = (result.Position - rootPos).Magnitude
            if dist < minDist then
                minDist = dist
                bestShorePos = result.Position + result.Normal * 2.5
            end
        end
    end

    return bestShorePos or (rootPos + Vector3.new(0, 15, 0))
end

local function handleSwimming(humanoid, hrp)
    if not WATER_EXIT then return false end

    local currentState = humanoid:GetState()
    BrainState.IsSwimming = (currentState == Enum.HumanoidStateType.Swimming)

    if BrainState.IsSwimming then
        local shorePos = findNearestShore(hrp.Position)
        local moveDir = (shorePos - hrp.Position).Unit

        humanoid:MoveTo(hrp.Position + moveDir * 10)
        humanoid.Jump = true

        if math.abs(hrp.AssemblyLinearVelocity.Y) < 1 then
            hrp.AssemblyLinearVelocity = Vector3.new(
                hrp.AssemblyLinearVelocity.X,
                28,
                hrp.AssemblyLinearVelocity.Z
            )
        end
        return true
    end
    return false
end

--------------------------------------------------------------------------------
-- DYNAMIC STRATEGY ENGINE
--------------------------------------------------------------------------------
local function DetermineOptimalStrategy(threat, role, hasGun, coins, maxCoins, murdererDist)
    if role == "Sheriff" or role == "Murderer" then 
        return "ATTACK" 
    end
    
    if murdererDist and murdererDist < 60 then
        return "ESCAPE"
    end
    
    if threat > 15 then return "ESCAPE" end 
    if hasGun then return "ATTACK" end      
    if coins >= maxCoins and maxCoins > 0 then return "HIDE" end 
    
    return "FARM" 
end

--------------------------------------------------------------------------------
-- COIN BAG CAP DETECTOR
--------------------------------------------------------------------------------
local function updateCoinBagStatus()
    local pGui = LocalPlayer:FindFirstChild("PlayerGui")
    if pGui then
        local mainGui = pGui:FindFirstChild("MainGui") or pGui:FindFirstChild("Game")
        if mainGui then
            local coinContainer = mainGui:FindFirstChild("CoinContainer", true) or mainGui:FindFirstChild("Coins", true)
            if coinContainer and coinContainer:FindFirstChild("TextLabel") then
                local text = coinContainer.TextLabel.Text
                local current, max = text:match("(%d+)/(%d+)")
                if current and max then
                    BrainState.CoinsCollected = tonumber(current)
                    BrainState.MaxCoins = tonumber(max)
                    return
                end
            end
        end
    end
end

--------------------------------------------------------------------------------
-- MULTI-EMOTE CONTROLLER
--------------------------------------------------------------------------------
local function stopCurrentEmote()
    local char, _, humanoid = getCharacter()
    if not humanoid then return end

    local animator = humanoid:FindFirstChildOfClass("Animator") or humanoid

    if currentEmoteTrack then
        pcall(function() currentEmoteTrack:Stop(0.1) end)
        currentEmoteTrack = nil
    end

    for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
        local tName = track.Name:lower()
        if tName:find("dance") or tName:find("emote") or track.Animation.AnimationId:find("50777") then
            track:Stop(0.1)
        end
    end
end

local function playDirectLobbyEmote()
    if not EMOTES_ENABLED then return end
    if os.clock() - lastEmoteTime < 3.2 then return end
    lastEmoteTime = os.clock()

    stopCurrentEmote()

    local nextIndex = math.random(1, #MM2_EMOTES)
    if nextIndex == lastEmoteIndex then
        nextIndex = (nextIndex % #MM2_EMOTES) + 1
    end
    lastEmoteIndex = nextIndex
    local emoteName = MM2_EMOTES[nextIndex]

    pcall(function()
        local remotes = ReplicatedStorage:FindFirstChild("Remotes")
        if remotes then
            local playEmoteRemote = remotes:FindFirstChild("PlayEmote") or remotes:FindFirstChild("Emote")
            if playEmoteRemote and playEmoteRemote:IsA("RemoteEvent") then
                playEmoteRemote:FireServer(emoteName)
                return
            end
        end

        local char, _, humanoid = getCharacter()
        if humanoid then
            local animator = humanoid:FindFirstChildOfClass("Animator") or humanoid
            local emoteAnim = Instance.new("Animation")
            local animId = FALLBACK_ANIMATIONS[math.random(1, #FALLBACK_ANIMATIONS)]
            emoteAnim.AnimationId = animId
            currentEmoteTrack = animator:LoadAnimation(emoteAnim)
            currentEmoteTrack:Play()

            task.delay(3.0, function()
                stopCurrentEmote()
            end)
        end
    end)
end

--------------------------------------------------------------------------------
-- ADVANCED MAP RECOGNITION & GEOMETRY ANALYZER
--------------------------------------------------------------------------------
local function scanAndAnalyzeMap()
    if os.clock() - mapScanTimer < 1.5 then return end
    mapScanTimer = os.clock()

    BrainState.CoverNodes = {}
    BrainState.WallNodes = {}
    BrainState.ChokePoints = {}

    local activeMap = nil
    for _, child in ipairs(Workspace:GetChildren()) do
        if child:IsA("Model") and child.Name ~= "Lobby" and (child:FindFirstChild("CoinContainer") or child:FindFirstChild("Spawns") or child:FindFirstChild("Doors") or child:FindFirstChild("Map")) then
            activeMap = child
            break
        end
    end

    if not activeMap then
        local normalMap = Workspace:FindFirstChild("Map") or Workspace:FindFirstChild("CurrentMap")
        if normalMap and normalMap:IsA("Model") then
            activeMap = normalMap
        end
    end

    if activeMap then
        BrainState.CurrentMapName = activeMap.Name
        BrainState.CurrentMapModel = activeMap

        local primaryParts = {}
        for _, part in ipairs(activeMap:GetDescendants()) do
            if part:IsA("BasePart") and part.CanCollide and part.Transparency < 0.95 then
                if part.Size.Y > 3 and (part.Size.X > 2 or part.Size.Z > 2) then
                    table.insert(primaryParts, part)
                    if #primaryParts >= 150 then break end
                end
            end
        end

        for _, part in ipairs(primaryParts) do
            local pPos = part.Position
            local pSize = part.Size

            table.insert(BrainState.CoverNodes, pPos + Vector3.new(pSize.X/2 + 4.0, 0, pSize.Z/2 + 4.0))
            table.insert(BrainState.CoverNodes, pPos - Vector3.new(pSize.X/2 + 4.0, 0, pSize.Z/2 + 4.0))
            table.insert(BrainState.CoverNodes, pPos + Vector3.new(-pSize.X/2 - 4.0, 0, pSize.Z/2 + 4.0))
            table.insert(BrainState.CoverNodes, pPos + Vector3.new(pSize.X/2 + 4.0, 0, -pSize.Z/2 - 4.0))

            table.insert(BrainState.WallNodes, {Position = pPos, Size = pSize})
        end
    else
        BrainState.CurrentMapName = "Lobby"
        BrainState.CurrentMapModel = nil
    end
end

--------------------------------------------------------------------------------
-- ADAPTIVE PARKOUR & SPATIAL ENGINE
--------------------------------------------------------------------------------
local function isPathClear(origin, target)
    local rayParams = RaycastParams.new()
    rayParams.FilterType = Enum.RaycastFilterType.Exclude
    local char, _, _ = getCharacter()
    if char then rayParams.FilterDescendantsInstances = {char} end
    rayParams.IgnoreWater = true

    local direction = target - origin
    local hit = Workspace:Raycast(origin, direction, rayParams)

    return hit == nil, hit
end

local function hasLineOfSight(origin, targetPos, ignoreChar)
    local rayParams = RaycastParams.new()
    rayParams.FilterType = Enum.RaycastFilterType.Exclude
    local filter = {}
    if ignoreChar then table.insert(filter, ignoreChar) end
    local char, _, _ = getCharacter()
    if char then table.insert(filter, char) end
    rayParams.FilterDescendantsInstances = filter
    rayParams.IgnoreWater = true

    local hitCenter = Workspace:Raycast(origin, targetPos - origin, rayParams)
    if not hitCenter then return true end

    local waistOrigin = origin + Vector3.new(0, 0.5, 0)
    local waistTarget = targetPos + Vector3.new(0, 0.5, 0)
    local hitWaist = Workspace:Raycast(waistOrigin, waistTarget - waistOrigin, rayParams)
    
    return hitWaist == nil
end

local function attemptDynamicParkour(hrp, humanoid, lookDir)
    if os.clock() - jumpCooldown < 0.5 then return false end

    local rayParams = RaycastParams.new()
    rayParams.FilterType = Enum.RaycastFilterType.Exclude
    rayParams.FilterDescendantsInstances = {hrp.Parent}
    rayParams.IgnoreWater = true
    
    local footHit = Workspace:Raycast(hrp.Position - Vector3.new(0, 2.2, 0), lookDir * 3.5, rayParams)
    local kneeHit = Workspace:Raycast(hrp.Position - Vector3.new(0, 1.0, 0), lookDir * 3.5, rayParams)
    local waistHit = Workspace:Raycast(hrp.Position, lookDir * 3.5, rayParams)
    local highHit = Workspace:Raycast(hrp.Position + Vector3.new(0, 2.0, 0), lookDir * 3.5, rayParams)

    if (footHit or kneeHit or waistHit) and not highHit then
        humanoid.Jump = true
        jumpCooldown = os.clock()
        if VISUALIZER_ENABLED then
            drawDebugTracer(hrp.Position, hrp.Position + Vector3.new(0, 4, 0), Color3.fromRGB(255, 0, 255))
        end
        return true
    end
    return false
end

--------------------------------------------------------------------------------
-- RE-ENGINEERED SMOOTH WALL SLIDING & WHISKER AVOIDANCE ENGINE
--------------------------------------------------------------------------------
local function getWhiskerAvoidanceVector(hrp, desiredDir, targetIsCoin, distToTarget)
    if not WALL_AVOIDANCE or BrainState.IsSwimming or desiredDir.Magnitude < 0.1 then return Vector3.zero end

    if targetIsCoin and distToTarget and distToTarget < 4.0 then
        return Vector3.zero
    end

    local rayParams = RaycastParams.new()
    rayParams.FilterType = Enum.RaycastFilterType.Exclude
    rayParams.FilterDescendantsInstances = {hrp.Parent}
    rayParams.IgnoreWater = true

    local lookDir = Vector3.new(desiredDir.X, 0, desiredDir.Z).Unit
    local scanAngles = {0, 30, -30, 60, -60}
    
    local avoidanceForce = Vector3.zero
    local obstacleDetected = false

    local origins = {
        hrp.Position - Vector3.new(0, 1.8, 0),
        hrp.Position - Vector3.new(0, 0.2, 0)
    }

    for _, origin in ipairs(origins) do
        for _, angle in ipairs(scanAngles) do
            local rad = math.rad(angle)
            local scanDir = (CFrame.Angles(0, rad, 0) * CFrame.new(lookDir)).Position.Unit
            local rayDist = (angle == 0) and 3.8 or 2.4

            local hit = Workspace:Raycast(origin, scanDir * rayDist, rayParams)

            if hit and hit.Instance and hit.Instance.CanCollide and not hit.Instance.Name:lower():find("door") and not hit.Instance.Name:lower():find("coin") then
                obstacleDetected = true
                local normal = hit.Normal
                
                local tangent = (desiredDir - (desiredDir:Dot(normal) * normal))
                if tangent.Magnitude > 0.05 then
                    tangent = tangent.Unit
                else
                    tangent = Vector3.new(-normal.Z, 0, normal.X)
                end

                local depthMultiplier = (rayDist - hit.Distance) / rayDist
                avoidanceForce = avoidanceForce + (tangent * (depthMultiplier * 2.5)) + (normal * (depthMultiplier * 1.5))

                if VISUALIZER_ENABLED then
                    drawDebugTracer(origin, hit.Position, Color3.fromRGB(255, 120, 30))
                end
            end
        end
    end

    if checkLedgeAndVoid(hrp, desiredDir) then
        avoidanceForce = avoidanceForce - (lookDir * 4.0)
    end

    if obstacleDetected then
        local char, _, humanoid = getCharacter()
        if humanoid then attemptDynamicParkour(hrp, humanoid, lookDir) end
    end

    BrainState.AvoidanceVector = avoidanceForce
    return avoidanceForce
end

--------------------------------------------------------------------------------
-- REAL-TIME THREAT & PATTERN DETECTOR
--------------------------------------------------------------------------------
local function scanFlyingKnives(hrp)
    if not KNIFE_DODGE then return nil end
    for _, obj in ipairs(Workspace:GetChildren()) do
        if (obj.Name == "Knife" or obj.Name:lower():find("knife") or obj.Name == "FlyingKnife") and obj:IsA("BasePart") then
            local vel = obj.AssemblyLinearVelocity or Vector3.zero
            if vel.Magnitude > 12 then
                local dist = (obj.Position - hrp.Position).Magnitude
                if dist < 45 then
                    return obj
                end
            end
        end
    end
    return nil
end

local function evaluateThreatLevel(murdererHrp)
    if not murdererHrp then
        BrainState.ThreatLevel = 0
        BrainState.MurdererDistance = 999
        BrainState.IsCornered = false
        if Camera.FieldOfView ~= defaultFOV then Camera.FieldOfView = defaultFOV end
        return 0
    end

    local char, hrp, _ = getCharacter()
    if not hrp then return 0 end

    local myPos = hrp.Position
    local mPos = murdererHrp.Position
    local dist = getDistance(myPos, mPos)
    BrainState.MurdererDistance = dist

    local threat = 0
    local murdererName = murdererHrp.Parent.Name

    local curTime = os.clock()
    if not PlayerPatterns[murdererName] then
        PlayerPatterns[murdererName] = {LastPos = mPos, LastMoveTime = curTime, CamperScore = 0}
    end
    
    local pat = PlayerPatterns[murdererName]
    local moveDist = (mPos - pat.LastPos).Magnitude
    if moveDist < 2.0 then
        if curTime - pat.LastMoveTime > 2.5 then
            pat.CamperScore = pat.CamperScore + 1
        end
    else
        pat.LastPos = mPos
        pat.LastMoveTime = curTime
        pat.CamperScore = math.max(0, pat.CamperScore - 0.5)
    end

    if dist < 18 then threat = threat + 100
    elseif dist < 35 then threat = threat + 80
    elseif dist < 60 then threat = threat + 50
    elseif dist < 90 then threat = threat + 25
    end

    local mVel = murdererHrp.AssemblyLinearVelocity or Vector3.zero
    if mVel.Magnitude > 2 then
        local moveDir = mVel.Unit
        local dirToMe = (myPos - mPos).Unit
        local dot = moveDir:Dot(dirToMe)
        if dot > 0.2 then threat = threat + 40 end
    end

    local clearLine = hasLineOfSight(mPos, myPos)
    if clearLine then threat = threat + 30 else threat = threat * 0.3 end
    
    if threat > 40 and CAMERA_LOCK then
        Camera.FieldOfView = math.clamp(defaultFOV + (threat - 40)/2, defaultFOV, 95)
    else
        Camera.FieldOfView = defaultFOV
    end

    BrainState.ThreatLevel = math.clamp(math.floor(threat), 0, 100)
    return BrainState.ThreatLevel
end

--------------------------------------------------------------------------------
-- ULTRA-RESPONSIVE ANTI-PANIC ESCAPE ENGINE
--------------------------------------------------------------------------------
local function getCoverEscapePosition(hrpPos, threatHrp, escapeDist)
    if not threatHrp then return hrpPos + Vector3.new(25, 0, 25) end

    local threatPos = threatHrp.Position
    local curTime = os.clock()

    local distToThreatNow = (threatPos - hrpPos).Magnitude
    local dynamicHysteresis = math.clamp(distToThreatNow / 40, 0.1, 0.4)

    if EscapeState.CurrentNode and (curTime - EscapeState.NodeSetTime < dynamicHysteresis) then
        local distToNode = (EscapeState.CurrentNode - hrpPos).Magnitude
        local threatMovedSignificantly = (threatPos - EscapeState.LastMurdererPos).Magnitude > 8
        
        if distToNode > 2.5 and not threatMovedSignificantly then
            return EscapeState.CurrentNode
        end
    end

    local awayDir = (hrpPos - threatPos).Unit
    local bestPos = nil
    local maxSafetyScore = -math.huge

    for _, learnedNode in ipairs(ParkourMemory.LearnedNodes) do
        local nodePos = learnedNode.Position
        local distToMe = (nodePos - hrpPos).Magnitude

        if distToMe < 60 and distToMe > 5 then
            local distToThreat = (nodePos - threatPos).Magnitude
            if distToThreat > distToMe + 10 then
                local parkourScore = (distToThreat * 3.5) - (distToMe * 1.0) + (learnedNode.Score * 40)
                if parkourScore > maxSafetyScore then
                    maxSafetyScore = parkourScore
                    bestPos = nodePos
                end
            end
        end
    end

    if #BrainState.CoverNodes > 0 then
        for _, nodePos in ipairs(BrainState.CoverNodes) do
            local distToMe = (nodePos - hrpPos).Magnitude
            if distToMe < 65 and distToMe > 6 then
                local visibleFromThreat = hasLineOfSight(threatPos, nodePos)
                local distToThreat = (nodePos - threatPos).Magnitude

                local nodeScore = (distToThreat * 3.0) - (distToMe * 1.2)
                if not visibleFromThreat then nodeScore = nodeScore + 200 end

                if nodeScore > maxSafetyScore then
                    maxSafetyScore = nodeScore
                    bestPos = nodePos
                end
            end
        end
    end

    if not bestPos then
        local rayParams = RaycastParams.new()
        rayParams.FilterType = Enum.RaycastFilterType.Exclude
        local char, _, _ = getCharacter()
        if char then rayParams.FilterDescendantsInstances = {char} end

        for i = 0, 15 do
            local angle = math.rad(i * 22.5)
            local scanDir = Vector3.new(
                awayDir.X * math.cos(angle) - awayDir.Z * math.sin(angle),
                0,
                awayDir.X * math.sin(angle) + awayDir.Z * math.cos(angle)
            ).Unit

            local hit = Workspace:Raycast(hrpPos, scanDir * escapeDist, rayParams)
            local clearDist = hit and hit.Distance or escapeDist
            local candPos = hrpPos + (scanDir * math.max(clearDist - 3.0, 5))

            local visibleFromThreat = hasLineOfSight(threatPos, candPos)
            local score = ((candPos - threatPos).Magnitude * 2.5) + clearDist
            if not visibleFromThreat then score = score + 120 end

            if score > maxSafetyScore then
                maxSafetyScore = score
                bestPos = candPos
            end
        end
    end

    local finalEscape = bestPos or (hrpPos + awayDir * escapeDist)

    EscapeState.CurrentNode = finalEscape
    EscapeState.NodeSetTime = curTime
    EscapeState.LastMurdererPos = threatPos

    if VISUALIZER_ENABLED then
        drawDebugTracer(hrpPos, finalEscape, Color3.fromRGB(0, 255, 200))
    end

    return finalEscape
end

--------------------------------------------------------------------------------
-- SMART GUN RETRIEVAL & FLANK DETOUR ENGINE
--------------------------------------------------------------------------------
local function isGunDropSafe(droppedGun, murdererHrp)
    if not droppedGun then return false end
    if not murdererHrp then return true end

    local gunPos = droppedGun.Position
    local mPos = murdererHrp.Position
    local mDistToGun = (gunPos - mPos).Magnitude

    local mName = murdererHrp.Parent.Name
    if PlayerPatterns[mName] and PlayerPatterns[mName].CamperScore > 4 and mDistToGun < 50 then
        return false
    end

    if mDistToGun < 38 then return false end

    local char, hrp, _ = getCharacter()
    if hrp then
        local myDistToGun = (hrp.Position - gunPos).Magnitude
        local myDistToM = (hrp.Position - mPos).Magnitude

        if myDistToM < 24 or (myDistToM < myDistToGun and mDistToGun < myDistToGun) then
            return false
        end
    end
    return true
end

local function getFlankGunPosition(hrpPos, gunPos, murdererPos)
    local gunToM = (murdererPos - gunPos).Unit
    local perpendicularDir = Vector3.new(-gunToM.Z, 0, gunToM.X)

    local optionA = gunPos + (perpendicularDir * 32)
    local optionB = gunPos - (perpendicularDir * 32)

    local distA = (hrpPos - optionA).Magnitude
    local distB = (hrpPos - optionB).Magnitude

    local chosenFlankNode = (distA < distB) and optionA or optionB

    drawDebugTracer(hrpPos, chosenFlankNode, Color3.fromRGB(255, 255, 0))
    return chosenFlankNode
end

--------------------------------------------------------------------------------
-- SMOOTH NON-JERKY NAVIGATION & CONTINUOUS MOVEMENT ENGINE
--------------------------------------------------------------------------------
local function navigateToSmooth(targetPos, isCoinTarget)
    local char, hrp, humanoid = getCharacter()
    if not char or not hrp or not humanoid then return end

    local dist = getDistance(hrp.Position, targetPos)

    if dist > 1.2 then
        stopCurrentEmote()
    end

    updateCameraTarget(targetPos)

    if isCoinTarget and dist < 8 then
        local passThroughTarget = targetPos + (targetPos - hrp.Position).Unit * 1.5
        humanoid:MoveTo(passThroughTarget)
        return
    end

    local clearLine, hitObject = isPathClear(hrp.Position, targetPos)
    local desiredDir = (targetPos - hrp.Position).Unit
    local avoidance = getWhiskerAvoidanceVector(hrp, desiredDir, isCoinTarget, dist)
    
    local finalTarget = targetPos

    if not clearLine or avoidance.Magnitude > 0.1 then
        local lidarWeight = (BrainState.BestOpenVisionDir.Magnitude > 0.1) and BrainState.BestOpenVisionDir * 0.3 or Vector3.zero
        local adjustedDir = (desiredDir + avoidance + lidarWeight).Unit
        
        smoothedMoveDir = smoothedMoveDir:Lerp(adjustedDir, 0.15)
        finalTarget = hrp.Position + (smoothedMoveDir * math.min(dist, 10))
    else
        smoothedMoveDir = desiredDir
    end

    if clearLine or dist < 6.0 then
        humanoid:MoveTo(finalTarget)
        cachedWaypoints = {}
        currentWaypointIndex = 1
        return
    end

    if getDistance(lastPathTarget, targetPos) > 4 or #cachedWaypoints == 0 or currentWaypointIndex > #cachedWaypoints then
        lastPathTarget = targetPos

        local path = PathfindingService:CreatePath({
            AgentRadius = 2.4,
            AgentHeight = 5.0,
            AgentCanJump = true,
            AgentJumpHeight = 9.5
        })

        local success, _ = pcall(function()
            path:ComputeAsync(hrp.Position, targetPos)
        end)

        if success and path.Status == Enum.PathStatus.Success then
            cachedWaypoints = path:GetWaypoints()
            currentWaypointIndex = 2
        else
            cachedWaypoints = {}
            if isCoinTarget and currentTargetObject then
                ignoredCoinsMemory[currentTargetObject] = os.clock() + 15
                currentTargetObject = nil
                currentTargetPos = nil
            else
                if BrainState.BestOpenVisionDir.Magnitude > 0.1 then
                    humanoid:MoveTo(hrp.Position + BrainState.BestOpenVisionDir * 12)
                else
                    humanoid:MoveTo(finalTarget)
                end
            end
            return
        end
    end

    if #cachedWaypoints > 0 and currentWaypointIndex <= #cachedWaypoints then
        local wayPoint = cachedWaypoints[currentWaypointIndex]
        local wpPos = wayPoint.Position

        local wpDir = (wpPos - hrp.Position).Unit
        local wpAvoidance = getWhiskerAvoidanceVector(hrp, wpDir, isCoinTarget, dist)
        if wpAvoidance.Magnitude > 0.1 then
            wpPos = hrp.Position + ((wpDir + wpAvoidance).Unit * 5)
        end

        humanoid:MoveTo(wpPos)

        if wayPoint.Action == Enum.PathWaypointAction.Jump and os.clock() - jumpCooldown > 0.5 then
            humanoid.Jump = true
            jumpCooldown = os.clock()
        end

        if getDistance(hrp.Position, wayPoint.Position) < 3.6 then
            currentWaypointIndex = currentWaypointIndex + 1
        end
    end
end

--------------------------------------------------------------------------------
-- PREDICTIVE AIM ENGINE & KNIFE THROWING LOGIC
--------------------------------------------------------------------------------
local function getPredictedPosition(targetHrp, projectileSpeed)
    if not targetHrp then return nil end
    local char, myHrp, _ = getCharacter()
    if not myHrp then return targetHrp.Position end

    local currentVel = targetHrp.AssemblyLinearVelocity or Vector3.zero
    local targetId = targetHrp:GetDebugId()
    local lastVel = targetLastVelocity[targetId] or currentVel
    targetLastVelocity[targetId] = currentVel

    local accel = (currentVel - lastVel) / 0.03
    local dist = (myHrp.Position - targetHrp.Position).Magnitude
    
    local speed = projectileSpeed or 260
    local timeToHit = dist / speed

    local predictedPos = targetHrp.Position + (currentVel * timeToHit) + (0.5 * accel * (timeToHit ^ 2))

    if targetHrp.Parent:FindFirstChild("Humanoid") and targetHrp.Parent.Humanoid.FloorMaterial == Enum.Material.Air then
        predictedPos = predictedPos + Vector3.new(0, -0.6, 0)
    end

    if VISUALIZER_ENABLED then
        drawDebugTracer(myHrp.Position, predictedPos, Color3.fromRGB(255, 255, 0))
    end

    return predictedPos
end

local function executeKnifeThrow(knifeTool, targetPos)
    local char, hrp, humanoid = getCharacter()
    if not char or not hrp or not knifeTool or not targetPos then return end
    if os.clock() - lastThrowTime < 0.9 then return end

    if knifeTool.Parent ~= char then
        humanoid:EquipTool(knifeTool)
        task.wait(0.02)
    end

    local lookVector = CFrame.lookAt(hrp.Position, targetPos)
    hrp.CFrame = lookVector

    updateCameraTarget(targetPos)

    pcall(function()
        local throwRemote = knifeTool:FindFirstChild("Throw") or knifeTool:FindFirstChild("ThrowKnife") or ReplicatedStorage:FindFirstChild("Throw", true)
        if throwRemote and throwRemote:IsA("RemoteEvent") then
            throwRemote:FireServer(targetPos)
        else
            knifeTool:Activate()
        end
    end)

    lastThrowTime = os.clock()
    if VISUALIZER_ENABLED then
        drawDebugTracer(hrp.Position, targetPos, Color3.fromRGB(255, 0, 0))
    end
end

local function executeRealTapAttack(tool, targetPos)
    local char, hrp, humanoid = getCharacter()
    if not char or not hrp or not humanoid or not tool or not targetPos then return end
    if os.clock() - lastShootTime < 0.12 then return end

    if tool.Parent ~= char then
        humanoid:EquipTool(tool)
    end

    local camera = Workspace.CurrentCamera
    if camera then
        local targetLook = Vector3.new(targetPos.X, hrp.Position.Y, targetPos.Z)
        hrp.CFrame = CFrame.lookAt(hrp.Position, targetLook)

        updateCameraTarget(targetPos)

        pcall(function()
            local shootRemotes = {
                tool:FindFirstChild("Shoot"),
                tool:FindFirstChild("ShootGun"),
                tool:FindFirstChild("RemoteEvent"),
                ReplicatedStorage:FindFirstChild("Shoot", true),
                ReplicatedStorage:FindFirstChild("ShootGun", true)
            }
            for _, rem in ipairs(shootRemotes) do
                if rem and rem:IsA("RemoteEvent") then
                    rem:FireServer(targetPos)
                    break
                end
            end
        end)

        task.spawn(function()
            pcall(function() tool:Activate() end)
        end)

        pcall(function()
            local screenPos, onScreen = camera:WorldToViewportPoint(targetPos)
            if onScreen then
                VirtualInputManager:SendMouseButtonEvent(screenPos.X, screenPos.Y, 0, true, game, 0)
                VirtualInputManager:SendMouseButtonEvent(screenPos.X, screenPos.Y, 0, false, game, 0)
            end
        end)

        lastShootTime = os.clock()
        if VISUALIZER_ENABLED then
            drawDebugTracer(hrp.Position, targetPos, Color3.fromRGB(0, 255, 255))
        end
    end
end

--------------------------------------------------------------------------------
-- TARGET PRIORITY & COIN CLUSTER MECHANICS
--------------------------------------------------------------------------------
local function isLobby()
    local char, hrp, _ = getCharacter()
    if not hrp then return true end

    local lobby = Workspace:FindFirstChild("Lobby")
    if lobby then
        local mainPart = lobby:FindFirstChildWhichIsA("BasePart", true)
        if mainPart and getDistance(hrp.Position, mainPart.Position) < 220 then
            return true
        end
    end

    for _, child in ipairs(Workspace:GetChildren()) do
        if child:IsA("Model") and child.Name ~= "Lobby" and (child:FindFirstChild("CoinContainer") or child:FindFirstChild("Spawns")) then
            return false
        end
    end
    return true
end

local function getMyRole()
    local char, _, _ = getCharacter()
    local backpack = LocalPlayer:FindFirstChild("Backpack")
    if not char then return "Innocent" end

    if char:FindFirstChild("Knife") or (backpack and backpack:FindFirstChild("Knife")) then
        return "Murderer"
    elseif char:FindFirstChild("Gun") or (backpack and backpack:FindFirstChild("Gun")) then
        return "Sheriff"
    end
    return "Innocent"
end

local function findSpecialPlayer(roleName)
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer and player.Character and player.Character:FindFirstChild("HumanoidRootPart") then
            local bp = player:FindFirstChild("Backpack")
            local char = player.Character
            if roleName == "Murderer" and (char:FindFirstChild("Knife") or (bp and bp:FindFirstChild("Knife"))) then
                return player
            elseif roleName == "Sheriff" and (char:FindFirstChild("Gun") or (bp and bp:FindFirstChild("Gun"))) then
                return player
            end
        end
    end
    return nil
end

local function findDroppedGun()
    for _, obj in ipairs(Workspace:GetDescendants()) do
        if obj.Name == "GunDrop" or (obj:IsA("Tool") and obj.Name == "Gun" and obj.Parent == Workspace) then
            if obj:IsA("BasePart") then return obj
            elseif obj:IsA("Model") or obj:IsA("Tool") then
                return obj.PrimaryPart or obj:FindFirstChild("Handle") or obj:FindFirstChildWhichIsA("BasePart")
            end
        end
    end
    return nil
end

local function getMurdererTarget()
    local sheriff = findSpecialPlayer("Sheriff")
    if sheriff and sheriff.Character and sheriff.Character:FindFirstChild("HumanoidRootPart") then
        return sheriff, true
    end

    local char, hrp, _ = getCharacter()
    if not hrp then return nil, false end

    local targets = {}
    local droppedGun = findDroppedGun()

    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer and p.Character and p.Character:FindFirstChild("HumanoidRootPart") then
            local tHrp = p.Character.HumanoidRootPart
            local dist = getDistance(hrp.Position, tHrp.Position)
            local dangerScore = dist
            
            if droppedGun then
                local distToGun = getDistance(tHrp.Position, droppedGun.Position)
                if distToGun < 30 then dangerScore = dangerScore - 50 end
            end
            
            table.insert(targets, {player = p, score = dangerScore})
        end
    end
    
    table.sort(targets, function(a,b) return a.score < b.score end)
    
    if #targets > 0 then
        return targets[1].player, false
    end
    return nil, false
end

-- DENSITY-AWARE COIN CLUSTER SEARCH
local function findNearestCoin(hrpPos)
    local murdererPlayer = findSpecialPlayer("Murderer")
    local murdererHrp = murdererPlayer and murdererPlayer.Character and murdererPlayer.Character:FindFirstChild("HumanoidRootPart")

    local nearestCoinObj = nil
    local maxScore = -math.huge

    local coinList = {}
    for _, obj in ipairs(Workspace:GetDescendants()) do
        if obj.Name:lower():find("coin") then
            if not ignoredCoinsMemory[obj] or os.clock() >= ignoredCoinsMemory[obj] then
                local part = obj:IsA("BasePart") and obj or (obj:IsA("Model") and (obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart")))
                if part and part:IsA("BasePart") and part.Transparency < 0.85 then
                    table.insert(coinList, {obj = obj, part = part, pos = part.Position})
                end
            end
        end
    end

    for _, item in ipairs(coinList) do
        local dist = getDistance(hrpPos, item.pos)
        if dist < 180 then
            local isVisible = hasLineOfSight(hrpPos, item.pos)
            
            local clusterBonus = 0
            for _, other in ipairs(coinList) do
                if other.obj ~= item.obj and (other.pos - item.pos).Magnitude < 16 then
                    clusterBonus = clusterBonus + 25
                end
            end

            local score = (300 - dist) + clusterBonus
            if not isVisible then score = score * 0.4 end

            if murdererHrp then
                local distToM = getDistance(item.pos, murdererHrp.Position)
                if distToM < 40 then 
                    score = score - 1500 
                end
            end

            if score > maxScore then
                maxScore = score
                nearestCoinObj = item.part
            end
        end
    end

    return nearestCoinObj
end

local function getRandomWanderPoint(hrpPos)
    for _ = 1, 6 do
        local rx = math.random(-30, 30)
        local rz = math.random(-30, 30)
        local candPos = hrpPos + Vector3.new(rx, 0, rz)
        if isPathClear(hrpPos, candPos) then
            return candPos
        end
    end
    
    if BrainState.BestOpenVisionDir.Magnitude > 0.1 then
        return hrpPos + BrainState.BestOpenVisionDir * 15
    end
    return hrpPos + Vector3.new(math.random(-15, 15), 0, math.random(-15, 15))
end

--------------------------------------------------------------------------------
-- ESP HIGHLIGHT MODULE
--------------------------------------------------------------------------------
local function applyHighlight(obj, color, name)
    if not obj then return end
    local hl = obj:FindFirstChild(name)
    if not hl then
        hl = Instance.new("Highlight")
        hl.Name = name
        hl.FillTransparency = 0.45
        hl.OutlineTransparency = 0
        hl.Parent = obj
    end
    hl.FillColor = color
    hl.OutlineColor = color
    hl.Enabled = ESP_ENABLED
end

local function updateESP()
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer and player.Character then
            local char = player.Character
            local hl = char:FindFirstChild("MM2_ESP_HL")

            if not ESP_ENABLED then
                if hl then hl.Enabled = false end
            else
                local bp = player:FindFirstChild("Backpack")
                if char:FindFirstChild("Knife") or (bp and bp:FindFirstChild("Knife")) then
                    applyHighlight(char, Color3.fromRGB(255, 50, 50), "MM2_ESP_HL")
                elseif char:FindFirstChild("Gun") or (bp and bp:FindFirstChild("Gun")) then
                    applyHighlight(char, Color3.fromRGB(50, 150, 255), "MM2_ESP_HL")
                else
                    applyHighlight(char, Color3.fromRGB(50, 255, 100), "MM2_ESP_HL")
                end
            end
        end
    end

    local droppedGun = findDroppedGun()
    if droppedGun then
        applyHighlight(droppedGun, Color3.fromRGB(255, 220, 0), "MM2_GUN_ESP")
    end
end

task.spawn(function()
    while true do
        task.wait(0.5)
        pcall(updateESP)
    end
end)

--------------------------------------------------------------------------------
-- ANTI-AFK ENGINE
--------------------------------------------------------------------------------
if VirtualUser then
    LocalPlayer.Idled:Connect(function()
        VirtualUser:CaptureController()
        VirtualUser:ClickButton2(Vector2.zero)
    end)
end

--------------------------------------------------------------------------------
-- MINIMIZABLE UI CONTROL GUI (NAME: MM2 BOT (BETA))
--------------------------------------------------------------------------------
pcall(function()
    local oldUI = safeGetGuiParent():FindFirstChild("MM2_BOT_BETA") or safeGetGuiParent():FindFirstChild("MM2_Mobile_AI_v102")
    if oldUI then oldUI:Destroy() end
end)

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "MM2_BOT_BETA"
ScreenGui.ResetOnSpawn = false
ScreenGui.Parent = safeGetGuiParent()

local MainFrame = Instance.new("Frame")
MainFrame.Size = UDim2.new(0, 230, 0, 435)
MainFrame.Position = UDim2.new(0.05, 0, 0.18, 0)
MainFrame.BackgroundColor3 = Color3.fromRGB(12, 12, 18)
MainFrame.Active = true
MainFrame.ClipsDescendants = true
MainFrame.Parent = ScreenGui

local MainCorner = Instance.new("UICorner")
MainCorner.CornerRadius = UDim.new(0, 10)
MainCorner.Parent = MainFrame

local MainStroke = Instance.new("UIStroke")
MainStroke.Thickness = 2
MainStroke.Color = Color3.fromRGB(50, 50, 70)
MainStroke.Parent = MainFrame

local TitleLabel = Instance.new("TextLabel")
TitleLabel.Size = UDim2.new(0.75, 0, 0, 26)
TitleLabel.Position = UDim2.new(0.05, 0, 0, 0)
TitleLabel.BackgroundTransparency = 1
TitleLabel.Text = "MM2 BOT (BETA)"
TitleLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
TitleLabel.TextSize = 10
TitleLabel.TextXAlignment = Enum.TextXAlignment.Left
TitleLabel.Font = Enum.Font.GothamBold
TitleLabel.Parent = MainFrame

local MinBtn = Instance.new("TextButton")
MinBtn.Size = UDim2.new(0, 24, 0, 22)
MinBtn.Position = UDim2.new(0.86, 0, 0.015, 0)
MinBtn.BackgroundColor3 = Color3.fromRGB(25, 25, 35)
MinBtn.TextColor3 = Color3.fromRGB(200, 200, 200)
MinBtn.TextSize = 12
MinBtn.Font = Enum.Font.GothamBold
MinBtn.Text = "[-]"
MinBtn.Parent = MainFrame

local MinBtnCorner = Instance.new("UICorner")
MinBtnCorner.CornerRadius = UDim.new(0, 4)
MinBtnCorner.Parent = MinBtn

local ToggleBtn = Instance.new("TextButton")
ToggleBtn.Size = UDim2.new(0.9, 0, 0, 24)
ToggleBtn.Position = UDim2.new(0.05, 0, 0.065, 0)
ToggleBtn.BackgroundColor3 = Color3.fromRGB(22, 22, 28)
ToggleBtn.TextColor3 = Color3.fromRGB(255, 60, 60)
ToggleBtn.TextSize = 10
ToggleBtn.Font = Enum.Font.GothamBold
ToggleBtn.Text = "BOT ENGINE: [ OFF ]"
ToggleBtn.Parent = MainFrame

local ToggleCorner = Instance.new("UICorner")
ToggleCorner.CornerRadius = UDim.new(0, 6)
ToggleCorner.Parent = ToggleBtn

local MapLabel = Instance.new("TextLabel")
MapLabel.Size = UDim2.new(0.9, 0, 0, 13)
MapLabel.Position = UDim2.new(0.05, 0, 0.125, 0)
MapLabel.BackgroundTransparency = 1
MapLabel.TextColor3 = Color3.fromRGB(120, 200, 255)
MapLabel.TextSize = 9
MapLabel.Font = Enum.Font.GothamBold
MapLabel.Text = "Map: Scanning..."
MapLabel.TextXAlignment = Enum.TextXAlignment.Left
MapLabel.Parent = MainFrame

local MemoryLabel = Instance.new("TextLabel")
MemoryLabel.Size = UDim2.new(0.9, 0, 0, 13)
MemoryLabel.Position = UDim2.new(0.05, 0, 0.155, 0)
MemoryLabel.BackgroundTransparency = 1
MemoryLabel.TextColor3 = Color3.fromRGB(255, 220, 100)
MemoryLabel.TextSize = 9
MemoryLabel.Font = Enum.Font.GothamBold
MemoryLabel.Text = "Parkour Nodes Learned: 0"
MemoryLabel.TextXAlignment = Enum.TextXAlignment.Left
MemoryLabel.Parent = MainFrame

local ThreatLabel = Instance.new("TextLabel")
ThreatLabel.Size = UDim2.new(0.9, 0, 0, 13)
ThreatLabel.Position = UDim2.new(0.05, 0, 0.185, 0)
ThreatLabel.BackgroundTransparency = 1
ThreatLabel.TextColor3 = Color3.fromRGB(255, 180, 60)
ThreatLabel.TextSize = 9
ThreatLabel.Font = Enum.Font.GothamBold
ThreatLabel.Text = "Threat Score: 0%"
ThreatLabel.TextXAlignment = Enum.TextXAlignment.Left
ThreatLabel.Parent = MainFrame

local StatusLabel = Instance.new("TextLabel")
StatusLabel.Size = UDim2.new(0.9, 0, 0, 13)
StatusLabel.Position = UDim2.new(0.05, 0, 0.215, 0)
StatusLabel.BackgroundTransparency = 1
StatusLabel.TextColor3 = Color3.fromRGB(180, 180, 180)
StatusLabel.TextSize = 9
StatusLabel.Font = Enum.Font.GothamMedium
StatusLabel.Text = "State: IDLE"
StatusLabel.TextXAlignment = Enum.TextXAlignment.Left
StatusLabel.Parent = MainFrame

local EspBtn = Instance.new("TextButton")
EspBtn.Size = UDim2.new(0.42, 0, 0, 19)
EspBtn.Position = UDim2.new(0.05, 0, 0.25, 0)
EspBtn.BackgroundColor3 = Color3.fromRGB(22, 22, 28)
EspBtn.TextColor3 = Color3.fromRGB(60, 255, 60)
EspBtn.TextSize = 9
EspBtn.Font = Enum.Font.GothamBold
EspBtn.Text = "ESP: ON"
EspBtn.Parent = MainFrame

local EspBtnCorner = Instance.new("UICorner")
EspBtnCorner.CornerRadius = UDim.new(0, 6)
EspBtnCorner.Parent = EspBtn

local AimBtn = Instance.new("TextButton")
AimBtn.Size = UDim2.new(0.42, 0, 0, 19)
AimBtn.Position = UDim2.new(0.53, 0, 0.25, 0)
AimBtn.BackgroundColor3 = Color3.fromRGB(22, 22, 28)
AimBtn.TextColor3 = Color3.fromRGB(60, 255, 60)
AimBtn.TextSize = 9
AimBtn.Font = Enum.Font.GothamBold
AimBtn.Text = "AIM: ON"
AimBtn.Parent = MainFrame

local AimBtnCorner = Instance.new("UICorner")
AimBtnCorner.CornerRadius = UDim.new(0, 6)
AimBtnCorner.Parent = AimBtn

local LearnBtn = Instance.new("TextButton")
LearnBtn.Size = UDim2.new(0.9, 0, 0, 19)
LearnBtn.Position = UDim2.new(0.05, 0, 0.305, 0)
LearnBtn.BackgroundColor3 = Color3.fromRGB(22, 22, 28)
LearnBtn.TextColor3 = Color3.fromRGB(60, 255, 60)
LearnBtn.TextSize = 9
LearnBtn.Font = Enum.Font.GothamBold
LearnBtn.Text = "PARKOUR LEARNING: ON"
LearnBtn.Parent = MainFrame

local LearnBtnCorner = Instance.new("UICorner")
LearnBtnCorner.CornerRadius = UDim.new(0, 6)
LearnBtnCorner.Parent = LearnBtn

local MatrixBtn = Instance.new("TextButton")
MatrixBtn.Size = UDim2.new(0.9, 0, 0, 19)
MatrixBtn.Position = UDim2.new(0.05, 0, 0.36, 0)
MatrixBtn.BackgroundColor3 = Color3.fromRGB(22, 22, 28)
MatrixBtn.TextColor3 = Color3.fromRGB(60, 255, 60)
MatrixBtn.TextSize = 9
MatrixBtn.Font = Enum.Font.GothamBold
MatrixBtn.Text = "3D PITCH LIDAR: ON"
MatrixBtn.Parent = MainFrame

local MatrixBtnCorner = Instance.new("UICorner")
MatrixBtnCorner.CornerRadius = UDim.new(0, 6)
MatrixBtnCorner.Parent = MatrixBtn

local WallBtn = Instance.new("TextButton")
WallBtn.Size = UDim2.new(0.9, 0, 0, 19)
WallBtn.Position = UDim2.new(0.05, 0, 0.415, 0)
WallBtn.BackgroundColor3 = Color3.fromRGB(22, 22, 28)
WallBtn.TextColor3 = Color3.fromRGB(60, 255, 60)
WallBtn.TextSize = 9
WallBtn.Font = Enum.Font.GothamBold
WallBtn.Text = "SMOOTH WALL SLIDING: ON"
WallBtn.Parent = MainFrame

local WallBtnCorner = Instance.new("UICorner")
WallBtnCorner.CornerRadius = UDim.new(0, 6)
WallBtnCorner.Parent = WallBtn

local WaterBtn = Instance.new("TextButton")
WaterBtn.Size = UDim2.new(0.9, 0, 0, 19)
WaterBtn.Position = UDim2.new(0.05, 0, 0.47, 0)
WaterBtn.BackgroundColor3 = Color3.fromRGB(22, 22, 28)
WaterBtn.TextColor3 = Color3.fromRGB(60, 255, 60)
WaterBtn.TextSize = 9
WaterBtn.Font = Enum.Font.GothamBold
WaterBtn.Text = "WATER RECOVERY: ON"
WaterBtn.Parent = MainFrame

local WaterBtnCorner = Instance.new("UICorner")
WaterBtnCorner.CornerRadius = UDim.new(0, 6)
WaterBtnCorner.Parent = WaterBtn

local DodgeBtn = Instance.new("TextButton")
DodgeBtn.Size = UDim2.new(0.9, 0, 0, 19)
DodgeBtn.Position = UDim2.new(0.05, 0, 0.525, 0)
DodgeBtn.BackgroundColor3 = Color3.fromRGB(22, 22, 28)
DodgeBtn.TextColor3 = Color3.fromRGB(60, 255, 60)
DodgeBtn.TextSize = 9
DodgeBtn.Font = Enum.Font.GothamBold
DodgeBtn.Text = "AUTO KNIFE DODGE: AUTO"
DodgeBtn.Parent = MainFrame

local DodgeBtnCorner = Instance.new("UICorner")
DodgeBtnCorner.CornerRadius = UDim.new(0, 6)
DodgeBtnCorner.Parent = DodgeBtn

local CamBtn = Instance.new("TextButton")
CamBtn.Size = UDim2.new(0.9, 0, 0, 19)
CamBtn.Position = UDim2.new(0.05, 0, 0.58, 0)
CamBtn.BackgroundColor3 = Color3.fromRGB(22, 22, 28)
CamBtn.TextColor3 = Color3.fromRGB(60, 255, 60)
CamBtn.TextSize = 9
CamBtn.Font = Enum.Font.GothamBold
CamBtn.Text = "AUTO CAMERA STEERING: ON"
CamBtn.Parent = MainFrame

local CamBtnCorner = Instance.new("UICorner")
CamBtnCorner.CornerRadius = UDim.new(0, 6)
CamBtnCorner.Parent = CamBtn

local StealthBtn = Instance.new("TextButton")
StealthBtn.Size = UDim2.new(0.9, 0, 0, 19)
StealthBtn.Position = UDim2.new(0.05, 0, 0.635, 0)
StealthBtn.BackgroundColor3 = Color3.fromRGB(22, 22, 28)
StealthBtn.TextColor3 = Color3.fromRGB(60, 255, 60)
StealthBtn.TextSize = 9
StealthBtn.Font = Enum.Font.GothamBold
StealthBtn.Text = "STEALTH TACTICS: ON"
StealthBtn.Parent = MainFrame

local StealthCorner = Instance.new("UICorner")
StealthCorner.CornerRadius = UDim.new(0, 6)
StealthCorner.Parent = StealthBtn

local NeuralBtn = Instance.new("TextButton")
NeuralBtn.Size = UDim2.new(0.9, 0, 0, 19)
NeuralBtn.Position = UDim2.new(0.05, 0, 0.69, 0)
NeuralBtn.BackgroundColor3 = Color3.fromRGB(22, 22, 28)
NeuralBtn.TextColor3 = Color3.fromRGB(60, 255, 60)
NeuralBtn.TextSize = 9
NeuralBtn.Font = Enum.Font.GothamBold
NeuralBtn.Text = "UNTOUCHABLE AI: ON"
NeuralBtn.Parent = MainFrame

local NeuralBtnCorner = Instance.new("UICorner")
NeuralBtnCorner.CornerRadius = UDim.new(0, 6)
NeuralBtnCorner.Parent = NeuralBtn

local HumanBtn = Instance.new("TextButton")
HumanBtn.Size = UDim2.new(0.9, 0, 0, 19)
HumanBtn.Position = UDim2.new(0.05, 0, 0.745, 0)
HumanBtn.BackgroundColor3 = Color3.fromRGB(22, 22, 28)
HumanBtn.TextColor3 = Color3.fromRGB(60, 255, 60)
HumanBtn.TextSize = 9
HumanBtn.Font = Enum.Font.GothamBold
HumanBtn.Text = "HUMAN BEHAVIOR: ON"
HumanBtn.Parent = MainFrame

local HumanBtnCorner = Instance.new("UICorner")
HumanBtnCorner.CornerRadius = UDim.new(0, 6)
HumanBtnCorner.Parent = HumanBtn

local VisBtn = Instance.new("TextButton")
VisBtn.Size = UDim2.new(0.9, 0, 0, 19)
VisBtn.Position = UDim2.new(0.05, 0, 0.80, 0)
VisBtn.BackgroundColor3 = Color3.fromRGB(22, 22, 28)
VisBtn.TextColor3 = Color3.fromRGB(60, 255, 60)
VisBtn.TextSize = 9
VisBtn.Font = Enum.Font.GothamBold
VisBtn.Text = "3D VISUALIZER: ON"
VisBtn.Parent = MainFrame

local VisBtnCorner = Instance.new("UICorner")
VisBtnCorner.CornerRadius = UDim.new(0, 6)
VisBtnCorner.Parent = VisBtn

MinBtn.Activated:Connect(function()
    IS_MINIMIZED = not IS_MINIMIZED
    local targetSize = IS_MINIMIZED and UDim2.new(0, 230, 0, 28) or UDim2.new(0, 230, 0, 435)

    TweenService:Create(MainFrame, TweenInfo.new(0.25, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {Size = targetSize}):Play()
    MinBtn.Text = IS_MINIMIZED and "[+]" or "[-]"

    for _, element in ipairs(MainFrame:GetChildren()) do
        if element:IsA("GuiObject") and element ~= TitleLabel and element ~= MinBtn and element ~= MainCorner and element ~= MainStroke then
            element.Visible = not IS_MINIMIZED
        end
    end
end)

local function updateUI()
    if AI_ENABLED then
        ToggleBtn.Text = "BOT ENGINE: [ ON ]"
        ToggleBtn.TextColor3 = Color3.fromRGB(60, 255, 60)
        MainStroke.Color = Color3.fromRGB(60, 255, 60)
    else
        ToggleBtn.Text = "BOT ENGINE: [ OFF ]"
        ToggleBtn.TextColor3 = Color3.fromRGB(255, 60, 60)
        MainStroke.Color = Color3.fromRGB(50, 50, 70)
        StatusLabel.Text = "State: OFF"
    end
end

ToggleBtn.Activated:Connect(function()
    AI_ENABLED = not AI_ENABLED
    currentTargetPos = nil
    stuckCheckTimer = 0
    cachedWaypoints = {}
    stopCurrentEmote()
    updateUI()

    if not AI_ENABLED then
        if Camera and isCameraOverridden then
            Camera.CameraType = Enum.CameraType.Custom
            isCameraOverridden = false
        end
        local _, _, humanoid = getCharacter()
        if humanoid then
            humanoid:MoveTo(humanoid.Parent.HumanoidRootPart.Position)
            if Camera.FieldOfView ~= defaultFOV then Camera.FieldOfView = defaultFOV end
        end
    end
end)

EspBtn.Activated:Connect(function() ESP_ENABLED = not ESP_ENABLED; EspBtn.Text = ESP_ENABLED and "ESP: ON" or "ESP: OFF"; EspBtn.TextColor3 = ESP_ENABLED and Color3.fromRGB(60, 255, 60) or Color3.fromRGB(255, 60, 60); updateESP() end)
AimBtn.Activated:Connect(function() SILENT_AIM = not SILENT_AIM; AimBtn.Text = SILENT_AIM and "AIM: ON" or "AIM: OFF"; AimBtn.TextColor3 = SILENT_AIM and Color3.fromRGB(60, 255, 60) or Color3.fromRGB(255, 60, 60) end)
LearnBtn.Activated:Connect(function() PARKOUR_LEARNING = not PARKOUR_LEARNING; LearnBtn.Text = PARKOUR_LEARNING and "PARKOUR LEARNING: ON" or "PARKOUR LEARNING: OFF"; LearnBtn.TextColor3 = PARKOUR_LEARNING and Color3.fromRGB(60, 255, 60) or Color3.fromRGB(255, 60, 60) end)
MatrixBtn.Activated:Connect(function() MATRIX_SCANNER = not MATRIX_SCANNER; MatrixBtn.Text = MATRIX_SCANNER and "3D PITCH LIDAR: ON" or "3D PITCH LIDAR: OFF"; MatrixBtn.TextColor3 = MATRIX_SCANNER and Color3.fromRGB(60, 255, 60) or Color3.fromRGB(255, 60, 60) end)
WallBtn.Activated:Connect(function() WALL_AVOIDANCE = not WALL_AVOIDANCE; WallBtn.Text = WALL_AVOIDANCE and "SMOOTH WALL SLIDING: ON" or "SMOOTH WALL SLIDING: OFF"; WallBtn.TextColor3 = WALL_AVOIDANCE and Color3.fromRGB(60, 255, 60) or Color3.fromRGB(255, 60, 60) end)
WaterBtn.Activated:Connect(function() WATER_EXIT = not WATER_EXIT; WaterBtn.Text = WATER_EXIT and "WATER RECOVERY: ON" or "WATER RECOVERY: OFF"; WaterBtn.TextColor3 = WATER_EXIT and Color3.fromRGB(60, 255, 60) or Color3.fromRGB(255, 60, 60) end)
DodgeBtn.Activated:Connect(function() KNIFE_DODGE = not KNIFE_DODGE; DodgeBtn.Text = KNIFE_DODGE and "AUTO KNIFE DODGE: AUTO" or "AUTO KNIFE DODGE: OFF"; DodgeBtn.TextColor3 = KNIFE_DODGE and Color3.fromRGB(60, 255, 60) or Color3.fromRGB(255, 60, 60) end)
CamBtn.Activated:Connect(function() CAMERA_LOCK = not CAMERA_LOCK; CamBtn.Text = CAMERA_LOCK and "AUTO CAMERA STEERING: ON" or "AUTO CAMERA STEERING: OFF"; CamBtn.TextColor3 = CAMERA_LOCK and Color3.fromRGB(60, 255, 60) or Color3.fromRGB(255, 60, 60) end)
StealthBtn.Activated:Connect(function() STEALTH_MODE = not STEALTH_MODE; StealthBtn.Text = STEALTH_MODE and "STEALTH TACTICS: ON" or "STEALTH TACTICS: OFF"; StealthBtn.TextColor3 = STEALTH_MODE and Color3.fromRGB(60, 255, 60) or Color3.fromRGB(255, 60, 60) end)
NeuralBtn.Activated:Connect(function() NEURAL_EVASION = not NEURAL_EVASION; NeuralBtn.Text = NEURAL_EVASION and "UNTOUCHABLE AI: ON" or "UNTOUCHABLE AI: OFF"; NeuralBtn.TextColor3 = NEURAL_EVASION and Color3.fromRGB(60, 255, 60) or Color3.fromRGB(255, 60, 60) end)
HumanBtn.Activated:Connect(function() HUMANIZER_ENABLED = not HUMANIZER_ENABLED; HumanBtn.Text = HUMANIZER_ENABLED and "HUMAN BEHAVIOR: ON" or "HUMAN BEHAVIOR: OFF"; HumanBtn.TextColor3 = HUMANIZER_ENABLED and Color3.fromRGB(60, 255, 60) or Color3.fromRGB(255, 60, 60) end)
VisBtn.Activated:Connect(function() VISUALIZER_ENABLED = not VISUALIZER_ENABLED; VisBtn.Text = VISUALIZER_ENABLED and "3D VISUALIZER: ON" or "3D VISUALIZER: OFF"; VisBtn.TextColor3 = VISUALIZER_ENABLED and Color3.fromRGB(60, 255, 60) or Color3.fromRGB(255, 60, 60) end)

local dragging, dragStart, startPos
MainFrame.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true; dragStart = input.Position; startPos = MainFrame.Position
    end
end)
MainFrame.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then dragging = false end
end)
UserInputService.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - dragStart
        MainFrame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
    end
end)

--------------------------------------------------------------------------------
-- HIGH-SPEED MAIN BOT BRAIN LOOP
--------------------------------------------------------------------------------
task.spawn(function()
    while true do
        task.wait(0.012)

        pcall(scanAndAnalyzeMap)
        pcall(updateCoinBagStatus)
        pcall(observePlayerMovements)

        MapLabel.Text = "Map: " .. BrainState.CurrentMapName
        MemoryLabel.Text = "Parkour Nodes Learned: " .. tostring(#ParkourMemory.LearnedNodes)

        if not AI_ENABLED then continue end

        local char = LocalPlayer.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local humanoid = char and char:FindFirstChild("Humanoid")
        
        if humanoid and humanoid.Health <= 0 then
            if not wasDeadLastFrame and hrp then
                logDeathPosition(hrp.Position)
                wasDeadLastFrame = true
            end
            continue
        elseif humanoid and humanoid.Health > 0 then
            wasDeadLastFrame = false
        end

        if not char or not hrp or not humanoid then continue end

        pcall(function() runMatrixScanner(hrp) end)

        if handleSwimming(humanoid, hrp) then
            StatusLabel.Text = "SWIMMING: Exiting Pool!"
            continue
        end

        local flyingKnife = scanFlyingKnives(hrp)
        if flyingKnife then
            humanoid.Jump = true
            local dodgeSide = hrp.CFrame.RightVector * (math.random() > 0.5 and 20 or -20)
            currentTargetPos = hrp.Position + dodgeSide
            isTargetCoin = false
            StatusLabel.Text = "DODGING FLYING KNIFE!"
            navigateToSmooth(currentTargetPos, false)
            continue
        end

        -- Reactive Dynamic Anti-Stuck System (FIXED THRESHOLD TO 1.2s TO ELIMINATE TWITCHING)
        if getDistance(hrp.Position, lastCheckPos) < 0.3 then
            stuckCheckTimer = stuckCheckTimer + 0.012
            if stuckCheckTimer > 1.2 then
                stopCurrentEmote()
                humanoid.Jump = true
                
                if currentTargetObject and isTargetCoin then
                    ignoredCoinsMemory[currentTargetObject] = os.clock() + 15
                    currentTargetObject = nil
                end

                local escapeDir = BrainState.BestOpenVisionDir.Magnitude > 0.1 and BrainState.BestOpenVisionDir or (hrp.CFrame.RightVector * (math.random() > 0.5 and 12 or -12))
                currentTargetPos = hrp.Position + (escapeDir * 12)
                isTargetCoin = false
                cachedWaypoints = {}
                stuckCheckTimer = 0
            end
        else
            stuckCheckTimer = 0
        end
        lastCheckPos = hrp.Position

        ------------------------------------------------------------------------
        -- MODE 1: LOBBY
        ------------------------------------------------------------------------
        if isLobby() then
            BrainState.ThreatLevel = 0
            ThreatLabel.Text = "Threat Score: 0% (Safe)"
            lobbyActionTimer = lobbyActionTimer + 0.012

            if lobbyActionTimer > math.random(3, 5) then
                lobbyActionTimer = 0
                local randVal = math.random(1, 100)

                if randVal <= 35 then
                    lobbyAction = "WANDER"; stopCurrentEmote()
                elseif randVal <= 65 then
                    lobbyAction = "SOCIALIZE"; stopCurrentEmote()
                    local otherPlayers = {}
                    for _, p in ipairs(Players:GetPlayers()) do
                        if p ~= LocalPlayer and p.Character and p.Character:FindFirstChild("HumanoidRootPart") then table.insert(otherPlayers, p) end
                    end
                    if #otherPlayers > 0 then lobbyTargetPlayer = otherPlayers[math.random(1, #otherPlayers)] end
                elseif randVal <= 90 then lobbyAction = "EMOTE"
                else lobbyAction = "IDLE"; stopCurrentEmote() end
            end

            if lobbyAction == "WANDER" then
                StatusLabel.Text = "LOBBY: Wandering & Scanning"
                isTargetCoin = false
                if not currentTargetPos or getDistance(hrp.Position, currentTargetPos) < 4 then
                    currentTargetPos = getRandomWanderPoint(hrp.Position)
                end
            elseif lobbyAction == "SOCIALIZE" and lobbyTargetPlayer and lobbyTargetPlayer.Character and lobbyTargetPlayer.Character:FindFirstChild("HumanoidRootPart") then
                StatusLabel.Text = "LOBBY: Socializing near " .. lobbyTargetPlayer.Name
                isTargetCoin = false
                local targetHrp = lobbyTargetPlayer.Character.HumanoidRootPart
                if getDistance(hrp.Position, targetHrp.Position) > 6 then
                    currentTargetPos = targetHrp.Position + Vector3.new(math.random(-3, 3), 0, math.random(-3, 3))
                else
                    hrp.CFrame = CFrame.lookAt(hrp.Position, Vector3.new(targetHrp.Position.X, hrp.Position.Y, targetHrp.Position.Z))
                    currentTargetPos = nil
                    playDirectLobbyEmote()
                end
            elseif lobbyAction == "EMOTE" then
                StatusLabel.Text = "LOBBY: Multi-Emote Combo"
                isTargetCoin = false
                currentTargetPos = nil
                playDirectLobbyEmote()
                if lobbyActionTimer > 3.0 then stopCurrentEmote(); lobbyAction = "WANDER" end
            else
                StatusLabel.Text = "LOBBY: AFK Inspection"
                isTargetCoin = false
                currentTargetPos = nil
            end

            if HUMANIZER_ENABLED and math.random(1, 200) == 1 then humanoid.Jump = true end

        ------------------------------------------------------------------------
        -- MODE 2: MATCH
        ------------------------------------------------------------------------
        else
            stopCurrentEmote()
            local role = getMyRole()
            local murdererPlayer = findSpecialPlayer("Murderer")
            local murdererHrp = murdererPlayer and murdererPlayer.Character and murdererPlayer.Character:FindFirstChild("HumanoidRootPart")

            local threatScore = evaluateThreatLevel(murdererHrp)
            ThreatLabel.Text = "Threat: " .. tostring(threatScore) .. "% | Dist: " .. tostring(math.floor(BrainState.MurdererDistance))

            local droppedGun = findDroppedGun()
            local hasWeapon = (role == "Sheriff" or role == "Murderer" or (droppedGun and isGunDropSafe(droppedGun, murdererHrp)))
            
            BrainState.CurrentStrategy = DetermineOptimalStrategy(
                threatScore, 
                role, 
                hasWeapon, 
                BrainState.CoinsCollected, 
                BrainState.MaxCoins,
                BrainState.MurdererDistance
            )

            --------------------------------------------------------------------
            -- EXECUTE STRATEGY & ADVANCED ANTI-CAMP CORNER LOGIC
            --------------------------------------------------------------------
            if role == "Murderer" then
                isTargetCoin = false
                local backpack = LocalPlayer:FindFirstChild("Backpack")
                local knife = char:FindFirstChild("Knife") or (backpack and backpack:FindFirstChild("Knife"))
                local targetPlayer, isGunUser = getMurdererTarget()

                if targetPlayer and targetPlayer.Character and targetPlayer.Character:FindFirstChild("HumanoidRootPart") then
                    local tHrp = targetPlayer.Character.HumanoidRootPart
                    local dist = getDistance(hrp.Position, tHrp.Position)
                    local clearLine = hasLineOfSight(hrp.Position, tHrp.Position)

                    if isGunUser and not clearLine then
                        StatusLabel.Text = "MURDERER: Fake Peek & Throw Knife!"
                        
                        if not PeekState.IsPeeking then
                            PeekState.IsPeeking = true
                            PeekState.TargetHrp = tHrp
                            PeekState.CoverPos = hrp.Position
                            PeekState.PeekPos = hrp.Position + (tHrp.Position - hrp.Position).Unit * 12
                            PeekState.Timer = os.clock()
                        end

                        if PeekState.IsPeeking then
                            local elapsed = os.clock() - PeekState.Timer
                            if elapsed < 0.38 then
                                currentTargetPos = PeekState.PeekPos
                            elseif elapsed < 0.68 then
                                if knife then
                                    local predictedPos = getPredictedPosition(tHrp, 210)
                                    executeKnifeThrow(knife, predictedPos or tHrp.Position)
                                end
                                currentTargetPos = PeekState.CoverPos
                            else
                                PeekState.IsPeeking = false
                            end
                        end
                    elseif isGunUser and clearLine then
                        StatusLabel.Text = "MURDERER: Flanking/Attacking Gun User"
                        if dist < 12 and knife then
                            executeRealTapAttack(knife, tHrp.Position)
                        elseif dist >= 12 and dist < 85 and knife then
                            local predictedPos = getPredictedPosition(tHrp, 210)
                            executeKnifeThrow(knife, predictedPos or tHrp.Position)
                            currentTargetPos = tHrp.Position
                        else
                            currentTargetPos = tHrp.Position
                        end
                    else
                        StatusLabel.Text = "MURDERER: Eliminating target"
                        currentTargetPos = tHrp.Position
                        if dist < 9 and knife then
                            executeRealTapAttack(knife, tHrp.Position)
                        elseif dist >= 12 and dist < 70 and knife then
                            local predictedPos = getPredictedPosition(tHrp, 210)
                            executeKnifeThrow(knife, predictedPos or tHrp.Position)
                        end
                    end
                else
                    StatusLabel.Text = "MURDERER: Searching victims"
                    wanderTimer = wanderTimer + 0.012
                    if not currentTargetPos or wanderTimer > 3.0 or getDistance(hrp.Position, currentTargetPos) < 4 then
                        wanderTimer = 0
                        currentTargetPos = getRandomWanderPoint(hrp.Position)
                    end
                end

            elseif role == "Sheriff" then
                isTargetCoin = false
                local backpack = LocalPlayer:FindFirstChild("Backpack")
                local gun = char:FindFirstChild("Gun") or (backpack and backpack:FindFirstChild("Gun"))

                if murdererHrp then
                    local dist = getDistance(hrp.Position, murdererHrp.Position)
                    StatusLabel.Text = "SHERIFF: Engaging Murderer!"

                    if threatScore > 75 then
                        currentTargetPos = getCoverEscapePosition(hrp.Position, murdererHrp, 35)
                        if os.clock() - jumpCooldown > 0.5 then humanoid.Jump = true; jumpCooldown = os.clock() end
                    elseif AUTO_STRAFE and dist < 65 then
                        local strafeDir = hrp.CFrame.RightVector * (math.sin(os.clock() * 10) * 16)
                        currentTargetPos = murdererHrp.Position + strafeDir
                    else
                        currentTargetPos = murdererHrp.Position
                    end

                    if gun then
                        local predictedPos = getPredictedPosition(murdererHrp, 280)
                        if predictedPos then
                            executeRealTapAttack(gun, predictedPos)
                        end
                    end
                else
                    wanderTimer = wanderTimer + 0.012
                    if not currentTargetPos or wanderTimer > 3.0 or getDistance(hrp.Position, currentTargetPos) < 4 then
                        wanderTimer = 0; currentTargetPos = getRandomWanderPoint(hrp.Position)
                    end
                end

            else -- INNOCENT
                if BrainState.CurrentStrategy == "ESCAPE" and murdererHrp then
                    isTargetCoin = false
                    StatusLabel.Text = "INNOCENT: Rapid Escape Sprint!"
                    
                    local escapeTarget = getCoverEscapePosition(hrp.Position, murdererHrp, 60)
                    
                    if AUTO_STRAFE and BrainState.MurdererDistance < 40 then
                        local strafeSide = hrp.CFrame.RightVector * (math.sin(os.clock() * 12) * 8)
                        escapeTarget = escapeTarget + strafeSide
                    end

                    currentTargetPos = escapeTarget

                    if (threatScore > 35 or BrainState.MurdererDistance < 32) and os.clock() - jumpCooldown > 0.5 then 
                        humanoid.Jump = true 
                        jumpCooldown = os.clock()
                    end
                    
                elseif droppedGun then
                    local gunPos = droppedGun.Position
                    local safeToPickup = isGunDropSafe(droppedGun, murdererHrp)

                    if safeToPickup then
                        isTargetCoin = false
                        StatusLabel.Text = "GUN SAFE: Rushing Gun Retrieval!"
                        currentTargetPos = gunPos
                        local verticalDiff = gunPos.Y - hrp.Position.Y
                        local horizDist = (Vector3.new(hrp.Position.X, 0, hrp.Position.Z) - Vector3.new(gunPos.X, 0, gunPos.Z)).Magnitude
                        if verticalDiff > 2.2 and horizDist < 10 and os.clock() - jumpCooldown > 0.6 then 
                            humanoid.Jump = true
                            jumpCooldown = os.clock()
                        end
                    else
                        isTargetCoin = false
                        if murdererHrp then
                            local mDistToGun = getDistance(gunPos, murdererHrp.Position)
                            StatusLabel.Text = "GUN CAMPED (" .. math.floor(mDistToGun) .. "m): Flanking & Holding Cover"
                            
                            local flankPoint = getFlankGunPosition(hrp.Position, gunPos, murdererHrp.Position)
                            
                            if getDistance(hrp.Position, murdererHrp.Position) < 38 then
                                currentTargetPos = getCoverEscapePosition(hrp.Position, murdererHrp, 48)
                            else
                                currentTargetPos = flankPoint
                            end
                        else
                            StatusLabel.Text = "WAITING: Waiting for Safe Gun Corridor"
                            currentTargetPos = gunPos + Vector3.new(20, 0, 20)
                        end
                    end
                    
                elseif BrainState.CurrentStrategy == "HIDE" then
                    isTargetCoin = false
                    StatusLabel.Text = "BAG FULL: Tactical Hiding"
                    if murdererHrp then currentTargetPos = getCoverEscapePosition(hrp.Position, murdererHrp, 60)
                    else
                        wanderTimer = wanderTimer + 0.012
                        if not currentTargetPos or wanderTimer > 4.0 then
                            wanderTimer = 0; currentTargetPos = getRandomWanderPoint(hrp.Position)
                        end
                    end
                    
                else -- FARM
                    local coinObj = findNearestCoin(hrp.Position)
                    if coinObj then
                        isTargetCoin = true
                        currentTargetObject = coinObj
                        StatusLabel.Text = "MATCH: Collecting Coin Safely"
                        currentTargetPos = coinObj.Position
                    else
                        isTargetCoin = false
                        currentTargetObject = nil
                        StatusLabel.Text = "MATCH: Tactical Wandering"
                        wanderTimer = wanderTimer + 0.012
                        if not currentTargetPos or wanderTimer > 3.0 or getDistance(hrp.Position, currentTargetPos) < 4 then
                            wanderTimer = 0; currentTargetPos = getRandomWanderPoint(hrp.Position)
                        end
                    end
                end
            end
        end

        ------------------------------------------------------------------------
        -- EXECUTE MOVEMENT
        ------------------------------------------------------------------------
        if currentTargetPos then
            navigateToSmooth(currentTargetPos, isTargetCoin)
        end
    end
end)

print("MM2 BOT (BETA) Loaded Successfully.")