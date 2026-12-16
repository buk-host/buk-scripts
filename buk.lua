-- Script Roblox com WindUI | Abas: Main e Jump

local WindUI = loadstring(game:HttpGet("https://raw.githubusercontent.com/Footagesus/WindUI/main/dist/main.lua"))()

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local player = Players.LocalPlayer

-- Retorna o Humanoid do personagem atual (ou nil)
local function humanoidAtual()
    local personagem = player.Character
    return personagem and personagem:FindFirstChildOfClass("Humanoid")
end

-- Guarda os valores originais do jogo (usados nos botões de resetar)
local personagemInicial = player.Character or player.CharacterAdded:Wait()
local humanoidInicial = personagemInicial:WaitForChild("Humanoid", 10)
local VELOCIDADE_PADRAO = humanoidInicial and humanoidInicial.WalkSpeed or 16
local PULO_PADRAO = humanoidInicial and humanoidInicial.JumpPower or 50

local velocidade, forcaPulo -- ficam vazios até você mexer nos sliders
local puloInfinito = false

local function aplicarVelocidade(humanoid)
    if humanoid and velocidade then
        humanoid.WalkSpeed = velocidade
    end
end

local function aplicarPulo(humanoid)
    if humanoid and forcaPulo then
        humanoid.UseJumpPower = true
        humanoid.JumpPower = forcaPulo
    end
end

---------------- JANELA ----------------
local Window = WindUI:CreateWindow({
    Title = "Meu Script",
    Icon = "zap",
    Folder = "MeuScript",
    Size = UDim2.fromOffset(500, 350),
    Theme = "Dark",
})

local MainTab = Window:Tab({ Title = "Main", Icon = "house" })
local JumpTab = Window:Tab({ Title = "Jump", Icon = "arrow-up" })

---------------- ABA MAIN ----------------
local SliderVelocidade = MainTab:Slider({
    Title = "Velocidade",
    Desc = "Velocidade de caminhada",
    Step = 1,
    Value = { Min = 0, Max = 200, Default = VELOCIDADE_PADRAO },
    Callback = function(valor)
        velocidade = tonumber(valor)
        aplicarVelocidade(humanoidAtual())
    end,
})

MainTab:Button({
    Title = "Resetar velocidade",
    Icon = "rotate-ccw",
    Callback = function()
        SliderVelocidade:Set(VELOCIDADE_PADRAO)
    end,
})

---------------- ABA JUMP ----------------
local SliderPulo = JumpTab:Slider({
    Title = "Força do pulo",
    Desc = "JumpPower do personagem",
    Step = 1,
    Value = { Min = 0, Max = 500, Default = PULO_PADRAO },
    Callback = function(valor)
        forcaPulo = tonumber(valor)
        aplicarPulo(humanoidAtual())
    end,
})

JumpTab:Toggle({
    Title = "Pulo infinito",
    Desc = "Permite pular no ar",
    Value = false,
    Callback = function(ativo)
        puloInfinito = ativo
    end,
})

JumpTab:Button({
    Title = "Resetar pulo",
    Icon = "rotate-ccw",
    Callback = function()
        SliderPulo:Set(PULO_PADRAO)
    end,
})

---------------- EVENTOS ----------------
UserInputService.JumpRequest:Connect(function()
    if not puloInfinito then return end

    local humanoid = humanoidAtual()
    if humanoid and humanoid.Health > 0 then
        humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
    end
end)

-- Reaplica os valores quando o personagem renasce
player.CharacterAdded:Connect(function(personagem)
    local humanoid = personagem:WaitForChild("Humanoid", 10)
    task.wait(0.5)
    aplicarVelocidade(humanoid)
    aplicarPulo(humanoid)
end)

---------------- LOCK-ON (somente Players) ----------------
local RunService = game:GetService("RunService")
local ALCANCE = 150 -- distância máxima em studs (ajustável pelo slider)
local alvo, marcador

-- Aba e slider do alcance do lock-on
local LockTab = Window:Tab({ Title = "Lock", Icon = "crosshair" })

LockTab:Slider({
    Title = "Alcance do lock",
    Desc = "Distância máxima do alvo (studs)",
    Step = 1,
    Value = { Min = 1, Max = 500, Default = ALCANCE },
    Callback = function(valor)
        ALCANCE = tonumber(valor) or ALCANCE
    end,
})

-- Botão fora da WindUI (apaga o antigo se executar de novo)
local pasta = (gethui and gethui()) or player:WaitForChild("PlayerGui")
local antigo = pasta:FindFirstChild("BotaoLockOn")
if antigo then antigo:Destroy() end

local gui = Instance.new("ScreenGui")
gui.Name = "BotaoLockOn"
gui.ResetOnSpawn = false
gui.DisplayOrder = 10
gui.Parent = pasta

local botao = Instance.new("TextButton")
botao.Size = UDim2.fromOffset(110, 44)
botao.Position = UDim2.new(1, -130, 0.4, 0)
botao.BackgroundColor3 = Color3.fromRGB(30, 30, 35)
botao.TextColor3 = Color3.new(1, 1, 1)
botao.Font = Enum.Font.GothamBold
botao.TextSize = 14
botao.Text = "LOCK: OFF"
botao.Parent = gui
Instance.new("UICorner", botao).CornerRadius = UDim.new(0, 10)

local function parteDoAlvo(modelo)
    return modelo:FindFirstChild("HumanoidRootPart") or modelo.PrimaryPart
end

local function alvoValido(modelo, origem)
    if not modelo or not modelo.Parent or not modelo:IsA("Model") then return false end
    local jogador = Players:GetPlayerFromCharacter(modelo)
    if not jogador or jogador == player then return false end -- só outros jogadores
    local humanoid = modelo:FindFirstChildOfClass("Humanoid")
    local parte = parteDoAlvo(modelo)
    return humanoid ~= nil and humanoid.Health > 0 and parte ~= nil
        and (parte.Position - origem).Magnitude <= ALCANCE
end

local function jogadorMaisProximo(origem)
    local melhor, menor = nil, math.huge
    for _, jogador in ipairs(Players:GetPlayers()) do
        local modelo = jogador.Character
        if modelo and alvoValido(modelo, origem) then
            local distancia = (parteDoAlvo(modelo).Position - origem).Magnitude
            if distancia < menor then
                melhor, menor = modelo, distancia
            end
        end
    end
    return melhor
end

local function definirAlvo(modelo)
    if marcador then marcador:Destroy() end
    marcador = nil
    alvo = modelo
    if modelo then
        marcador = Instance.new("Highlight")
        marcador.FillTransparency = 0.7
        marcador.Adornee = modelo
        marcador.Parent = modelo
    end
    botao.Text = modelo and "LOCK: ON" or "LOCK: OFF"
end

gui.Destroying:Connect(function()
    if marcador then marcador:Destroy() end
end)

-- Arrastar o botão (mouse ou toque)
local toque, inicioToque, inicioPos, moveu

botao.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        toque, moveu = input, false
        inicioToque, inicioPos = input.Position, botao.Position
    end
end)

UserInputService.InputChanged:Connect(function(input)
    if not toque then return end
    local mouse = toque.UserInputType == Enum.UserInputType.MouseButton1
        and input.UserInputType == Enum.UserInputType.MouseMovement
    if input == toque or mouse then
        local delta = input.Position - inicioToque
        if delta.Magnitude > 8 then moveu = true end
        if moveu then
            botao.Position = UDim2.new(
                inicioPos.X.Scale, inicioPos.X.Offset + delta.X,
                inicioPos.Y.Scale, inicioPos.Y.Offset + delta.Y
            )
        end
    end
end)

UserInputService.InputEnded:Connect(function(input)
    if input == toque or input.UserInputType == Enum.UserInputType.MouseButton1 then
        toque = nil
    end
end)

-- Clique: liga ou desliga
botao.Activated:Connect(function()
    if moveu then return end
    if alvo then
        definirAlvo(nil)
        return
    end

    local humanoid = humanoidAtual()
    local raiz = humanoid and humanoid.RootPart
    if raiz then definirAlvo(jogadorMaisProximo(raiz.Position)) end

    if not alvo then
        botao.Text = "SEM PLAYER"
        task.delay(1, function()
            if not alvo then botao.Text = "LOCK: OFF" end
        end)
    end
end)

-- Mantém a câmera no alvo
pcall(function() RunService:UnbindFromRenderStep("LockOn") end)
RunService:BindToRenderStep("LockOn", Enum.RenderPriority.Camera.Value + 1, function()
    if not alvo then return end

    local humanoid = humanoidAtual()
    local raiz = humanoid and humanoid.RootPart
    if not raiz or humanoid.Health <= 0 then
        definirAlvo(nil)
        return
    end

    if not alvoValido(alvo, raiz.Position) then
        definirAlvo(jogadorMaisProximo(raiz.Position)) -- passa para o próximo
        return
    end

    local camera = workspace.CurrentCamera
    camera.CFrame = CFrame.lookAt(camera.CFrame.Position, parteDoAlvo(alvo).Position)
end)

MainTab:Select()
