--[[
	montclair.solutions  -  UI library (template)
	Pure UI: no game logic. Every control only stores its own state and fires
	the Callback you give it.

	-- from GitHub (raw link):
	local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/YOUR_USER/YOUR_REPO/main/MontclairUI.lua"))()
	-- or, as a ModuleScript in Studio:
	-- local Library = require(path.to.MontclairUI)
	local Window  = Library:CreateWindow({ Title = "montclair", Subtitle = ".solutions" })
	local Tab     = Window:AddTab("Combat")
	local Sub     = Tab:AddSubTab("SubTab1")
	local Box     = Sub:AddGroupbox("Checkboxes", "Left")
	Box:AddToggle("Toggle 1", { Callback = function(on) end })
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")

local LocalPlayer = Players.LocalPlayer

local Library = {
	Theme = {
		Background = Color3.fromRGB(18, 19, 24),
		Panel = Color3.fromRGB(27, 28, 34),
		Element = Color3.fromRGB(13, 14, 18),
		Hover = Color3.fromRGB(38, 40, 50),
		Border = Color3.fromRGB(47, 49, 60),
		Accent = Color3.fromRGB(112, 145, 210),
		Text = Color3.fromRGB(222, 224, 230),
		Sub = Color3.fromRGB(170, 173, 184),
		Dim = Color3.fromRGB(98, 101, 112),
		Good = Color3.fromRGB(80, 175, 95),
		Bad = Color3.fromRGB(232, 72, 72),
		Warn = Color3.fromRGB(235, 170, 60),
		Font = Enum.Font.Ubuntu,
		TextSize = 13,
	},
	_keybinds = {},
	_pressBinds = {},
	Elements = {},
	_themeHooks = {},
	_accentHooks = {},
	_glowOf = setmetatable({}, { __mode = "k" }),
	Providers = {},
	Settings = { Blur = true, BlurSize = 12, Glow = true, Ripple = true },
	_z = 1,
}
local Theme = Library.Theme

local TOP, SIDEBAR, FOOT = 26, 118, 18
local MIN_SIZE = Vector2.new(480, 300)

------------------------------------------------------------------ helpers

local function create(class, props, children)
	local inst = Instance.new(class)
	local parent
	for k, v in pairs(props or {}) do
		if k == "Parent" then
			parent = v
		else
			inst[k] = v
		end
	end
	for _, c in ipairs(children or {}) do
		c.Parent = inst
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

local function stroke(parent, color)
	return create("UIStroke", {
		Color = color or Theme.Border,
		Thickness = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = parent,
	})
end

local function newLabel(props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.BorderSizePixel = 0
	l.Font = Theme.Font
	l.TextSize = Theme.TextSize
	l.TextColor3 = Theme.Text
	l.TextXAlignment = Enum.TextXAlignment.Left
	for k, v in pairs(props) do
		l[k] = v
	end
	return l
end

local function newButton(props)
	local b = Instance.new("TextButton")
	b.AutoButtonColor = false
	b.BorderSizePixel = 0
	b.Font = Theme.Font
	b.TextSize = Theme.TextSize
	b.TextColor3 = Theme.Text
	b.Text = ""
	for k, v in pairs(props) do
		b[k] = v
	end
	return b
end

local function tween(inst, time, props, style, dir)
	local t = TweenService:Create(
		inst,
		TweenInfo.new(time, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out),
		props
	)
	t:Play()
	return t
end

local function keyOf(c)
	for k, v in pairs(Theme) do
		if typeof(v) == "Color3" and v == c then
			return k
		end
	end
end

local function hoverable(btn, base, over)
	local baseKey, overKey = keyOf(base), keyOf(over)
	btn.MouseEnter:Connect(function()
		tween(btn, 0.12, { BackgroundColor3 = overKey and Theme[overKey] or over })
	end)
	btn.MouseLeave:Connect(function()
		tween(btn, 0.18, { BackgroundColor3 = baseKey and Theme[baseKey] or base })
	end)
end

local function fire(cb, ...)
	if cb then
		local ok, err = pcall(cb, ...)
		if not ok then
			warn("[montclair.solutions] callback error: " .. tostring(err))
		end
	end
end

local function register(flag, element)
	if flag then
		Library.Elements[flag] = element
	end
end

local function hex(c)
	return "#" .. c:ToHex()
end

local function isPress(i)
	return i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch
end

-- Runs onMove(mouseLocation) while the mouse is held; stops on release.
local function beginDrag(onMove)
	local move, up
	move = UserInputService.InputChanged:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch then
			onMove(UserInputService:GetMouseLocation())
		end
	end)
	up = UserInputService.InputEnded:Connect(function(i)
		if isPress(i) then
			move:Disconnect()
			up:Disconnect()
		end
	end)
	onMove(UserInputService:GetMouseLocation())
end

local function bringToFront(frame)
	Library._z += 2
	frame.ZIndex = Library._z
	local glow = Library._glowOf[frame]
	if glow then
		glow.ZIndex = Library._z - 1
	end
end

local function makeDraggable(handle, target)
	handle.InputBegan:Connect(function(i)
		if not isPress(i) then
			return
		end
		bringToFront(target)
		local start = UserInputService:GetMouseLocation()
		local origin = target.Position
		beginDrag(function(m)
			local d = m - start
			target.Position = UDim2.new(origin.X.Scale, origin.X.Offset + d.X, origin.Y.Scale, origin.Y.Offset + d.Y)
		end)
	end)
end

local function keyName(k)
	local n = k.Name
	if #n > 6 then
		n = string.sub(n, 1, 6)
	end
	return n
end

------------------------------------------------------------------ gui root + popups

local function getGui()
	if Library._gui and Library._gui.Parent then
		return Library._gui, Library._overlay
	end
	local gui = create("ScreenGui", {
		Name = "MontclairUI",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 1000,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
	Library._gui = gui
	Library._overlay = create("Frame", {
		Name = "Overlay",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 1000000,
		Parent = gui,
	})
	gui:GetPropertyChangedSignal("Enabled"):Connect(function()
		if Library._applyBlur then
			Library._applyBlur()
		end
	end)
	if Library._applyBlur then
		Library._applyBlur()
	end
	return gui, Library._overlay
end

local activePopup
local function closePopup()
	if activePopup then
		activePopup:Destroy()
		activePopup = nil
	end
end

local function openPopup(anchor, size, build, alignRight)
	closePopup()
	local _, overlay = getGui()
	local catcher = newButton({
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 1,
		Parent = overlay,
	})
	catcher.MouseButton1Down:Connect(closePopup)
	local pos = anchor.AbsolutePosition
	local x = alignRight and (pos.X + anchor.AbsoluteSize.X - size.X) or pos.X
	local y = pos.Y + anchor.AbsoluteSize.Y + 2
	local view = overlay.AbsoluteSize
	if y + size.Y > view.Y then
		y = pos.Y - size.Y - 2
	end
	x = math.clamp(x, 0, math.max(0, view.X - size.X))
	local frame = create("Frame", {
		BackgroundColor3 = Theme.Element,
		BorderSizePixel = 0,
		Active = true,
		Size = UDim2.fromOffset(size.X, size.Y),
		Position = UDim2.fromOffset(x, y),
		ZIndex = 2,
		Parent = catcher,
	})
	stroke(frame)
	activePopup = catcher
	build(frame)
	frame.ClipsDescendants = true
	frame.Size = UDim2.fromOffset(size.X, 0)
	tween(frame, 0.16, { Size = UDim2.fromOffset(size.X, size.Y) }, Enum.EasingStyle.Quint)
	return frame
end

------------------------------------------------------------------ global input (keybinds + toggle key)

-- Tooltip that appears after hovering a control for a moment.
local function attachTooltip(obj, text)
	if not text then
		return
	end
	local token, tip, conn = 0, nil, nil
	local function hide()
		token += 1
		if conn then
			conn:Disconnect()
			conn = nil
		end
		if tip then
			tip:Destroy()
			tip = nil
		end
	end
	obj.MouseEnter:Connect(function()
		token += 1
		local mine = token
		task.delay(0.45, function()
			if mine ~= token or tip then
				return
			end
			local _, overlay = getGui()
			tip = newLabel({
				Text = text,
				TextSize = 12,
				BackgroundTransparency = 0,
				BackgroundColor3 = Theme.Element,
				Size = UDim2.fromOffset(0, 20),
				AutomaticSize = Enum.AutomaticSize.X,
				ZIndex = 50,
				Parent = overlay,
			})
			create("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), Parent = tip })
			stroke(tip)
			conn = RunService.RenderStepped:Connect(function()
				local mp = UserInputService:GetMouseLocation()
				tip.Position = UDim2.fromOffset(mp.X + 14, mp.Y + 16)
			end)
		end)
	end)
	obj.MouseLeave:Connect(hide)
	obj.Destroying:Connect(hide)
end

UserInputService.InputBegan:Connect(function(input, processed)
	if input.UserInputType ~= Enum.UserInputType.Keyboard then
		return
	end
	local listening = Library._listening
	if listening then
		Library._listening = nil
		if input.KeyCode == Enum.KeyCode.Escape then
			listening.set(nil)
		else
			listening.set(input.KeyCode)
		end
		return
	end
	if processed then
		return
	end
	if Library.ToggleKey and input.KeyCode == Library.ToggleKey and Library._gui then
		Library._gui.Enabled = not Library._gui.Enabled
		closePopup()
		return
	end
	for _, t in ipairs(Library._keybinds) do
		if t.Key and t.Key == input.KeyCode then
			t:Set(not t.Value)
		end
	end
	for _, k in ipairs(Library._pressBinds) do
		if k.Key and k.Key == input.KeyCode then
			fire(k.Callback)
		end
	end
end)

------------------------------------------------------------------ standalone element builders

local GuiService = game:GetService("GuiService")

-- Click ripple: a ring that expands from the cursor when you click on the UI.
local function overUI(pos)
	local gui = Library._gui
	if not gui then
		return false
	end
	local function inside(o)
		local p, s = o.AbsolutePosition, o.AbsoluteSize
		return pos.X >= p.X and pos.X <= p.X + s.X and pos.Y >= p.Y and pos.Y <= p.Y + s.Y
	end
	for _, c in ipairs(gui:GetChildren()) do
		if c:IsA("GuiObject") and c.Visible and c.Name ~= "Glow" and c.Name ~= "Overlay" and inside(c) then
			return true
		end
	end
	if activePopup then
		local f = activePopup:FindFirstChildWhichIsA("Frame")
		if f and inside(f) then
			return true
		end
	end
	return false
end

local function ripple(pos)
	local _, overlay = getGui()
	local ring = create("Frame", {
		Name = "Ripple",
		BackgroundColor3 = Theme.Accent,
		BackgroundTransparency = 0.8,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(pos.X, pos.Y),
		Size = UDim2.fromOffset(6, 6),
		ZIndex = 60,
		Parent = overlay,
	})
	create("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = ring })
	local st = create("UIStroke", {
		Color = Theme.Accent,
		Thickness = 1.5,
		Transparency = 0.1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = ring,
	})
	tween(ring, 0.5, { Size = UDim2.fromOffset(46, 46), BackgroundTransparency = 1 }, Enum.EasingStyle.Quint)
	tween(st, 0.5, { Transparency = 1 }, Enum.EasingStyle.Quint)
	task.delay(0.6, function()
		ring:Destroy()
	end)
end

UserInputService.InputBegan:Connect(function(input)
	if not Library.Settings.Ripple or not (Library._gui and Library._gui.Enabled) then
		return
	end
	local pos
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		pos = UserInputService:GetMouseLocation()
	elseif input.UserInputType == Enum.UserInputType.Touch then
		pos = Vector2.new(input.Position.X, input.Position.Y + GuiService:GetGuiInset().Y)
	end
	if pos and overUI(pos) then
		ripple(pos)
	end
end)

function Library:SetRipple(on)
	Library.Settings.Ripple = on and true or false
end

-- Dropdown. opts: Values, Default, Callback, Flag, Tooltip,
--   Multi = true     -> several values can be ticked; Value is an array
--   Searchable = true -> search box in the list (automatic when there are more than 8 values)
-- With a `text` the name sits above the box; without one only the box is made.
local function buildDropdown(parent, text, opts)
	opts = opts or {}
	local multi = opts.Multi == true
	local dd = { Type = "Dropdown", Multi = multi, Values = opts.Values or {} }
	dd.Value = multi and {} or (opts.Default or dd.Values[1])

	local holder = parent
	if text then
		holder = create("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 40),
			Parent = parent,
		})
		newLabel({ Text = text, TextColor3 = Theme.Sub, Size = UDim2.new(1, 0, 0, 16), Parent = holder })
	end
	local btn = newButton({
		BackgroundColor3 = Theme.Element,
		Position = text and UDim2.fromOffset(0, 18) or UDim2.new(),
		Size = UDim2.new(1, 0, 0, 22),
		Parent = holder,
	})
	dd.Frame = text and holder or btn
	stroke(btn)
	hoverable(btn, Theme.Element, Theme.Hover)
	local lbl = newLabel({
		Position = UDim2.fromOffset(8, 0),
		Size = UDim2.new(1, -26, 1, 0),
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = btn,
	})
	newLabel({
		Text = "+",
		TextColor3 = Theme.Sub,
		TextXAlignment = Enum.TextXAlignment.Right,
		Position = UDim2.new(1, -16, 0, 0),
		Size = UDim2.fromOffset(10, 22),
		Parent = btn,
	})

	local function valueText()
		if not multi then
			return tostring(dd.Value)
		end
		local n = #dd.Value
		if n == 0 then
			return "None"
		elseif n <= 2 then
			return table.concat(dd.Value, ", ")
		end
		return n .. " selected"
	end
	local function render()
		lbl.Text = valueText()
	end

	local function normalize(v)
		if not multi then
			return v
		end
		local set = {}
		if type(v) == "table" then
			for _, x in ipairs(v) do
				set[x] = true
			end
		elseif v ~= nil then
			set[v] = true
		end
		local out = {}
		for _, x in ipairs(dd.Values) do
			if set[x] then
				out[#out + 1] = x
			end
		end
		return out
	end
	function dd:Set(v, silent)
		self.Value = normalize(v)
		render()
		if not silent then
			fire(opts.Callback, self.Value)
		end
	end
	function dd:SetValues(values)
		self.Values = values
		if multi then
			self.Value = normalize(self.Value)
		elseif not table.find(values, self.Value) then
			self.Value = values[1]
		end
		render()
	end

	local function open()
		local values = dd.Values
		local searchable = opts.Searchable
		if searchable == nil then
			searchable = #values > 8
		end
		local width = btn.AbsoluteSize.X
		local top = searchable and 26 or 0
		local function heightFor(count)
			return top + math.min(math.max(count, 1), 8) * 20 + 2
		end
		openPopup(btn, Vector2.new(width, heightFor(#values)), function(f)
			local search
			if searchable then
				search = create("TextBox", {
					BackgroundColor3 = Theme.Background,
					BorderSizePixel = 0,
					Font = Theme.Font,
					TextSize = 12,
					TextColor3 = Theme.Text,
					PlaceholderText = "Search...",
					PlaceholderColor3 = Theme.Dim,
					Text = "",
					ClearTextOnFocus = false,
					TextXAlignment = Enum.TextXAlignment.Left,
					Position = UDim2.fromOffset(3, 3),
					Size = UDim2.new(1, -6, 0, 20),
					Parent = f,
				})
				create("UIPadding", { PaddingLeft = UDim.new(0, 6), Parent = search })
				stroke(search)
			end
			local list = create("ScrollingFrame", {
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Position = UDim2.fromOffset(0, top),
				Size = UDim2.new(1, 0, 1, -top),
				CanvasSize = UDim2.new(),
				AutomaticCanvasSize = Enum.AutomaticSize.Y,
				ScrollBarThickness = 2,
				ScrollBarImageColor3 = Theme.Accent,
				Parent = f,
			})
			create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Parent = list })

			local rows = {}
			local function selected(v)
				if multi then
					return table.find(dd.Value, v) ~= nil
				end
				return dd.Value == v
			end
			local function paint(entry, instant)
				local on = selected(entry.value)
				entry.label.TextColor3 = on and Theme.Accent or Theme.Text
				if entry.check then
					local size = on and UDim2.fromOffset(6, 6) or UDim2.fromOffset(0, 0)
					if instant then
						entry.check.Size = size
					else
						tween(entry.check, 0.12, { Size = size })
					end
				end
			end
			for i, v in ipairs(values) do
				local row = newButton({
					BackgroundColor3 = Theme.Hover,
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 20),
					LayoutOrder = i,
					Parent = list,
				})
				local entry = { button = row, value = v }
				local labelX = 8
				if multi then
					local box = create("Frame", {
						BackgroundColor3 = Theme.Background,
						BorderSizePixel = 0,
						Position = UDim2.new(0, 8, 0.5, -5),
						Size = UDim2.fromOffset(10, 10),
						Parent = row,
					})
					stroke(box)
					entry.check = create("Frame", {
						BackgroundColor3 = Theme.Accent,
						BorderSizePixel = 0,
						AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.fromScale(0.5, 0.5),
						Size = UDim2.fromOffset(0, 0),
						Parent = box,
					})
					labelX = 26
				end
				entry.label = newLabel({
					Text = tostring(v),
					Position = UDim2.fromOffset(labelX, 0),
					Size = UDim2.new(1, -labelX - 4, 1, 0),
					TextTruncate = Enum.TextTruncate.AtEnd,
					Parent = row,
				})
				rows[i] = entry
				paint(entry, true)
				row.MouseEnter:Connect(function()
					row.BackgroundTransparency = 0
				end)
				row.MouseLeave:Connect(function()
					row.BackgroundTransparency = 1
				end)
				row.MouseButton1Click:Connect(function()
					if multi then
						local nextValue = table.clone(dd.Value)
						local at = table.find(nextValue, v)
						if at then
							table.remove(nextValue, at)
						else
							table.insert(nextValue, v)
						end
						dd:Set(nextValue)
						for _, e in ipairs(rows) do
							paint(e)
						end
					else
						closePopup()
						dd:Set(v)
					end
				end)
			end

			if search then
				search:GetPropertyChangedSignal("Text"):Connect(function()
					local q = string.lower(search.Text)
					local count = 0
					for _, e in ipairs(rows) do
						local show = q == "" or string.find(string.lower(tostring(e.value)), q, 1, true) ~= nil
						e.button.Visible = show
						if show then
							count += 1
						end
					end
					tween(f, 0.1, { Size = UDim2.fromOffset(width, heightFor(count)) })
				end)
				task.defer(function()
					pcall(function()
						search:CaptureFocus()
					end)
				end)
			end
		end)
	end
	dd.Open = open
	btn.MouseButton1Click:Connect(open)

	if multi then
		dd.Value = normalize(opts.Default)
	end
	render()
	attachTooltip(btn, opts.Tooltip)
	register(opts.Flag, dd)
	return dd
end

local function buildButton(parent, text, callback, tooltip)
	local b = newButton({
		Text = text,
		BackgroundColor3 = Theme.Element,
		Size = UDim2.new(1, 0, 0, 22),
		Parent = parent,
	})
	stroke(b)
	hoverable(b, Theme.Element, Theme.Hover)
	b.MouseButton1Click:Connect(function()
		b.BackgroundColor3 = Theme.Accent
		tween(b, 0.35, { BackgroundColor3 = Theme.Hover })
		fire(callback)
	end)
	attachTooltip(b, tooltip)
	return b
end

------------------------------------------------------------------ groupbox

local Groupbox = {}
Groupbox.__index = Groupbox

-- A 1-2px accent line that fades out towards both ends (the glow on top of boxes and tabs).
local function fadeLine(parent, y, height)
	local line = create("Frame", {
		BackgroundColor3 = Theme.Accent,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, y),
		Size = UDim2.new(1, 0, 0, height),
		Parent = parent,
	})
	create("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 0.1),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = line,
	})
	return line
end

-- Light-to-dark gradient laid over an accent-coloured frame (checkbox and slider fills).
local function shine(frame)
	create("UIGradient", {
		Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(138, 138, 150)),
		Rotation = 90,
		Parent = frame,
	})
end

-- opts: TitleColor (e.g. Theme.Bad for a warning box),
--       Collapsible (default true: click the title to fold the box), Collapsed (start folded)
local function newGroupbox(column, title, opts)
	opts = opts or {}
	local frame = create("Frame", {
		BackgroundColor3 = Theme.Panel,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = column,
	})
	stroke(frame)
	create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Parent = frame })
	local header = newButton({
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 24),
		LayoutOrder = 1,
		Parent = frame,
	})
	fadeLine(header, 0, 2)
	newLabel({
		Text = title,
		TextColor3 = opts.TitleColor or Theme.Text,
		Position = UDim2.fromOffset(8, 4),
		Size = UDim2.new(1, -34, 1, -4),
		Parent = header,
	})
	local collapsible = opts.Collapsible ~= false
	local mark
	if collapsible then
		mark = newLabel({
			Text = "-",
			TextColor3 = Theme.Dim,
			TextXAlignment = Enum.TextXAlignment.Right,
			Position = UDim2.new(1, -24, 0, 4),
			Size = UDim2.fromOffset(16, 20),
			Parent = header,
		})
	end
	local body = create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 2,
		Parent = frame,
	})
	create("UIPadding", {
		PaddingLeft = UDim.new(0, 8),
		PaddingRight = UDim.new(0, 8),
		PaddingTop = UDim.new(0, 0),
		PaddingBottom = UDim.new(0, 8),
		Parent = body,
	})
	create("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, Parent = body })
	local g = setmetatable({
		Frame = frame,
		Body = body,
		Items = {},
		TitleLower = string.lower(title),
		Collapsed = false,
		_mark = mark,
	}, Groupbox)
	if collapsible then
		header.MouseButton1Click:Connect(function()
			g:SetCollapsed(not g.Collapsed)
		end)
		header.MouseEnter:Connect(function()
			tween(mark, 0.12, { TextColor3 = Theme.Text })
		end)
		header.MouseLeave:Connect(function()
			tween(mark, 0.15, { TextColor3 = Theme.Dim })
		end)
		if opts.Collapsed then
			g:SetCollapsed(true, true)
		end
	end
	return g
end

-- Fold / unfold the box (animated unless `instant`).
function Groupbox:SetCollapsed(collapsed, instant)
	collapsed = collapsed and true or false
	if self.Collapsed == collapsed then
		return
	end
	self.Collapsed = collapsed
	local body = self.Body
	if self._mark then
		self._mark.Text = collapsed and "+" or "-"
	end
	self._anim = (self._anim or 0) + 1
	local mine = self._anim
	if instant then
		body.Visible = not collapsed
		if not collapsed then
			body.ClipsDescendants = false
			body.AutomaticSize = Enum.AutomaticSize.Y
			body.Size = UDim2.new(1, 0, 0, 0)
		end
		return
	end
	task.spawn(function()
		if collapsed then
			local h = body.AbsoluteSize.Y
			body.AutomaticSize = Enum.AutomaticSize.None
			body.Size = UDim2.new(1, 0, 0, h)
			body.ClipsDescendants = true
			tween(body, 0.2, { Size = UDim2.new(1, 0, 0, 0) }, Enum.EasingStyle.Quint).Completed:Wait()
			if self._anim == mine then
				body.Visible = false
			end
		else
			-- measure the natural height while hidden, then grow to it
			body.Visible = false
			body.ClipsDescendants = false
			body.AutomaticSize = Enum.AutomaticSize.Y
			body.Size = UDim2.new(1, 0, 0, 0)
			RunService.Heartbeat:Wait()
			local h = body.AbsoluteSize.Y
			if self._anim ~= mine then
				return
			end
			body.AutomaticSize = Enum.AutomaticSize.None
			body.Size = UDim2.new(1, 0, 0, 0)
			body.ClipsDescendants = true
			body.Visible = true
			tween(body, 0.22, { Size = UDim2.new(1, 0, 0, h) }, Enum.EasingStyle.Quint).Completed:Wait()
			if self._anim == mine then
				body.ClipsDescendants = false
				body.AutomaticSize = Enum.AutomaticSize.Y
				body.Size = UDim2.new(1, 0, 0, 0)
			end
		end
	end)
end

-- remembers a row so the window search box can hide / show it
function Groupbox:_track(frame, text)
	table.insert(self.Items, { frame = frame, text = string.lower(text or "") })
end

function Groupbox:AddLabel(text)
	local l = newLabel({
		Text = text,
		TextColor3 = Theme.Dim,
		Size = UDim2.new(1, 0, 0, 16),
		Parent = self.Body,
	})
	self:_track(l, text)
	return l
end

function Groupbox:AddButton(text, callback, tooltip)
	local b = buildButton(self.Body, text, callback, tooltip)
	self:_track(b, text)
	return b
end

function Groupbox:AddDropdown(text, opts)
	local dd = buildDropdown(self.Body, text, opts)
	self:_track(dd.Frame, text)
	return dd
end

-- opts: Default, Callback, Flag, Tooltip,
--   Keybind = true  -> small key box on the right (DefaultKey = Enum.KeyCode.X also turns it on)
function Groupbox:AddToggle(text, opts)
	opts = opts or {}
	local toggle = { Type = "Toggle", Value = false, Key = opts.DefaultKey }
	local row = newButton({
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 20),
		Parent = self.Body,
	})
	local box = create("Frame", {
		BackgroundColor3 = Theme.Element,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(11, 11),
		Position = UDim2.new(0, 0, 0.5, -5),
		Parent = row,
	})
	stroke(box)
	local fill = create("Frame", {
		BackgroundColor3 = Theme.Accent,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(0, 0),
		Parent = box,
	})
	shine(fill)
	local lbl = newLabel({
		Text = text,
		TextColor3 = Theme.Dim,
		Position = UDim2.fromOffset(19, 0),
		Size = UDim2.new(1, -68, 1, 0),
		Parent = row,
	})
	function toggle:Set(v, silent)
		self.Value = v and true or false
		if self.Value then
			tween(fill, 0.22, { Size = UDim2.fromOffset(9, 9) }, Enum.EasingStyle.Back)
		else
			tween(fill, 0.12, { Size = UDim2.fromOffset(0, 0) })
		end
		tween(lbl, 0.15, { TextColor3 = self.Value and Theme.Text or Theme.Dim })
		if not silent then
			fire(opts.Callback, self.Value)
		end
	end
	row.MouseButton1Click:Connect(function()
		toggle:Set(not toggle.Value)
	end)
	if opts.Keybind == true or opts.DefaultKey then
		local kb = newButton({
			BackgroundColor3 = Theme.Element,
			TextColor3 = Theme.Sub,
			TextSize = 12,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, 0, 0.5, 0),
			Size = UDim2.fromOffset(44, 16),
			Parent = row,
		})
		stroke(kb)
		local function render(listening)
			kb.Text = listening and "..." or (toggle.Key and keyName(toggle.Key) or "None")
			kb.TextColor3 = listening and Theme.Accent or Theme.Sub
		end
		kb.MouseButton1Click:Connect(function()
			Library._listening = {
				set = function(key)
					toggle.Key = key
					render(false)
				end,
			}
			render(true)
		end)
		render(false)
		function toggle:SetKey(name)
			local ok, key = pcall(function()
				return name and Enum.KeyCode[name] or nil
			end)
			self.Key = ok and key or nil
			render(false)
		end
		table.insert(Library._keybinds, toggle)
	end
	toggle:Set(opts.Default or false, true)
	attachTooltip(row, opts.Tooltip)
	register(opts.Flag, toggle)
	self:_track(row, text)
	return toggle
end

function Groupbox:AddTextbox(text, opts)
	opts = opts or {}
	local tb = { Type = "Textbox", Value = opts.Default or "" }
	local holder = create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 40),
		Parent = self.Body,
	})
	newLabel({ Text = text, TextColor3 = Theme.Sub, Size = UDim2.new(1, 0, 0, 16), Parent = holder })
	local box = create("TextBox", {
		BackgroundColor3 = Theme.Element,
		BorderSizePixel = 0,
		Font = Theme.Font,
		TextSize = Theme.TextSize,
		TextColor3 = Theme.Text,
		PlaceholderText = opts.Placeholder or "",
		PlaceholderColor3 = Theme.Dim,
		Text = tb.Value,
		ClearTextOnFocus = false,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(0, 18),
		Size = UDim2.new(1, 0, 0, 22),
		Parent = holder,
	})
	create("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), Parent = box })
	local st = stroke(box)
	box.Focused:Connect(function()
		tween(st, 0.15, { Color = Theme.Accent })
	end)
	box.FocusLost:Connect(function(enter)
		tween(st, 0.2, { Color = Theme.Border })
		tb.Value = box.Text
		fire(opts.Callback, box.Text, enter)
	end)
	function tb:Set(v, silent)
		self.Value = tostring(v)
		box.Text = self.Value
		if not silent then
			fire(opts.Callback, self.Value, false)
		end
	end
	attachTooltip(box, opts.Tooltip)
	register(opts.Flag, tb)
	self:_track(holder, text)
	return tb
end

function Groupbox:AddKeybind(text, opts)
	opts = opts or {}
	local kb = { Type = "Keybind", Key = opts.Default, Callback = opts.Callback }
	local row = create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 20),
		Parent = self.Body,
	})
	newLabel({ Text = text, TextColor3 = Theme.Sub, Size = UDim2.new(1, -52, 1, 0), Parent = row })
	local btn = newButton({
		BackgroundColor3 = Theme.Element,
		TextColor3 = Theme.Sub,
		TextSize = 12,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(44, 16),
		Parent = row,
	})
	stroke(btn)
	local function render(listening)
		btn.Text = listening and "..." or (kb.Key and keyName(kb.Key) or "None")
		btn.TextColor3 = listening and Theme.Accent or Theme.Sub
	end
	btn.MouseButton1Click:Connect(function()
		Library._listening = {
			set = function(key)
				kb.Key = key
				render(false)
			end,
		}
		render(true)
	end)
	function kb:Set(k)
		if type(k) == "string" then
			local ok, e = pcall(function()
				return Enum.KeyCode[k]
			end)
			k = ok and e or nil
		end
		self.Key = k
		render(false)
	end
	render(false)
	table.insert(Library._pressBinds, kb)
	attachTooltip(btn, opts.Tooltip)
	register(opts.Flag, kb)
	self:_track(row, text)
	return kb
end

-- The value is written in the middle of the bar, like the original menu.
function Groupbox:AddSlider(text, opts)
	opts = opts or {}
	local min, max = opts.Min or 0, opts.Max or 100
	local inc = opts.Increment or 1
	local slider = { Type = "Slider", Value = min }
	local holder = create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 36),
		Parent = self.Body,
	})
	newLabel({ Text = text, TextColor3 = Theme.Sub, Size = UDim2.new(1, 0, 0, 16), Parent = holder })
	local bar = newButton({
		BackgroundColor3 = Theme.Element,
		Position = UDim2.fromOffset(0, 18),
		Size = UDim2.new(1, 0, 0, 16),
		Parent = holder,
	})
	stroke(bar)
	local fill = create("Frame", {
		BackgroundColor3 = Theme.Accent,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(0, 1),
		Parent = bar,
	})
	shine(fill)
	local valLabel = newLabel({
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 2,
		Parent = bar,
	})
	function slider:Set(val, silent)
		val = math.clamp(math.round(val / inc) * inc, min, max)
		val = tonumber(string.format("%.4f", val))
		self.Value = val
		fill.Size = UDim2.fromScale((val - min) / math.max(max - min, 1e-9), 1)
		valLabel.Text = tostring(val) .. (opts.Suffix or "")
		if not silent then
			fire(opts.Callback, val)
		end
	end
	bar.InputBegan:Connect(function(i)
		if isPress(i) then
			beginDrag(function(m)
				local rel = math.clamp((m.X - bar.AbsolutePosition.X) / math.max(bar.AbsoluteSize.X, 1), 0, 1)
				slider:Set(min + (max - min) * rel)
			end)
		end
	end)
	slider:Set(opts.Default or min, true)
	attachTooltip(bar, opts.Tooltip)
	register(opts.Flag, slider)
	self:_track(holder, text)
	return slider
end

function Groupbox:AddColorPicker(text, opts)
	opts = opts or {}
	local cp = { Type = "ColorPicker", Value = opts.Default or Color3.new(1, 1, 1) }
	local h, s, v = cp.Value:ToHSV()
	local row = newButton({
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 20),
		Parent = self.Body,
	})
	newLabel({ Text = text, TextColor3 = Theme.Sub, Size = UDim2.new(1, -34, 1, 0), Parent = row })
	local swatch = create("Frame", {
		BackgroundColor3 = cp.Value,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(1, 0.5),
		Size = UDim2.fromOffset(26, 12),
		Position = UDim2.new(1, 0, 0.5, 0),
		Parent = row,
	})
	swatch:SetAttribute("NoTheme", true) -- the user's chosen colour must never be re-themed
	stroke(swatch)

	local refreshPopup
	local function apply(silent)
		cp.Value = Color3.fromHSV(h, s, v)
		swatch.BackgroundColor3 = cp.Value
		if refreshPopup then
			refreshPopup()
		end
		if not silent then
			fire(opts.Callback, cp.Value)
		end
	end
	function cp:Set(c, silent)
		h, s, v = c:ToHSV()
		apply(silent)
	end

	row.MouseButton1Click:Connect(function()
		openPopup(swatch, Vector2.new(164, 152), function(f)
			local sv = create("Frame", {
				BackgroundColor3 = Color3.fromHSV(h, 1, 1),
				BorderSizePixel = 0,
				Position = UDim2.fromOffset(8, 8),
				Size = UDim2.fromOffset(148, 96),
				Parent = f,
			})
			stroke(sv)
			local white = create("Frame", {
				BackgroundColor3 = Color3.new(1, 1, 1),
				BorderSizePixel = 0,
				Size = UDim2.fromScale(1, 1),
				Parent = sv,
			})
			create("UIGradient", { Transparency = NumberSequence.new(0, 1), Parent = white })
			local black = create("Frame", {
				BackgroundColor3 = Color3.new(0, 0, 0),
				BorderSizePixel = 0,
				Size = UDim2.fromScale(1, 1),
				Parent = sv,
			})
			create("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(1, 0), Parent = black })
			local cursor = create("Frame", {
				BackgroundColor3 = Color3.new(1, 1, 1),
				BorderSizePixel = 0,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Size = UDim2.fromOffset(6, 6),
				ZIndex = 3,
				Parent = sv,
			})
			stroke(cursor, Color3.new(0, 0, 0))
			local svHit = newButton({ BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 4, Parent = sv })

			local hue = create("Frame", {
				BackgroundColor3 = Color3.new(1, 1, 1),
				BorderSizePixel = 0,
				Position = UDim2.fromOffset(8, 112),
				Size = UDim2.fromOffset(148, 10),
				Parent = f,
			})
			stroke(hue)
			create("UIGradient", {
				Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 0, 0)),
					ColorSequenceKeypoint.new(1 / 6, Color3.fromRGB(255, 255, 0)),
					ColorSequenceKeypoint.new(2 / 6, Color3.fromRGB(0, 255, 0)),
					ColorSequenceKeypoint.new(3 / 6, Color3.fromRGB(0, 255, 255)),
					ColorSequenceKeypoint.new(4 / 6, Color3.fromRGB(0, 0, 255)),
					ColorSequenceKeypoint.new(5 / 6, Color3.fromRGB(255, 0, 255)),
					ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 0, 0)),
				}),
				Parent = hue,
			})
			local hueCursor = create("Frame", {
				BackgroundColor3 = Color3.new(1, 1, 1),
				BorderSizePixel = 0,
				AnchorPoint = Vector2.new(0.5, 0),
				Size = UDim2.new(0, 2, 1, 0),
				ZIndex = 3,
				Parent = hue,
			})
			local hueHit = newButton({ BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 4, Parent = hue })

			local hexLabel = newLabel({
				TextColor3 = Theme.Dim,
				Position = UDim2.fromOffset(8, 128),
				Size = UDim2.new(1, -16, 0, 16),
				Parent = f,
			})

			refreshPopup = function()
				sv.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
				cursor.Position = UDim2.fromScale(s, 1 - v)
				hueCursor.Position = UDim2.fromScale(h, 0)
				hexLabel.Text = string.upper(hex(cp.Value))
			end
			f.Destroying:Connect(function()
				refreshPopup = nil
			end)

			svHit.InputBegan:Connect(function(i)
				if isPress(i) then
					beginDrag(function(m)
						s = math.clamp((m.X - sv.AbsolutePosition.X) / sv.AbsoluteSize.X, 0, 1)
						v = 1 - math.clamp((m.Y - sv.AbsolutePosition.Y) / sv.AbsoluteSize.Y, 0, 1)
						apply()
					end)
				end
			end)
			hueHit.InputBegan:Connect(function(i)
				if isPress(i) then
					beginDrag(function(m)
						h = math.clamp((m.X - hue.AbsolutePosition.X) / hue.AbsoluteSize.X, 0, 0.999)
						apply()
					end)
				end
			end)
			refreshPopup()
		end, true)
	end)
	attachTooltip(row, opts.Tooltip)
	register(opts.Flag, cp)
	self:_track(row, text)
	return cp
end

------------------------------------------------------------------ window / tabs

local HEADER, TABROW, SUBROW = 24, 24, 24
local Window, Tab, SubTab = {}, {}, {}
Window.__index = Window
Tab.__index = Tab
SubTab.__index = SubTab

-- opts: TitleColor (e.g. Theme.Bad for a warning box)
function SubTab:AddGroupbox(title, side, opts)
	local column = (side == "Right") and self.Right or self.Left
	local g = newGroupbox(column, title, opts)
	table.insert(self.Groupboxes, g)
	return g
end

function Tab:AddSubTab(name)
	local window = self.Window
	local sub = setmetatable({ Name = name, Window = window, Groupboxes = {} }, SubTab)
	sub.Button = newButton({
		Text = name,
		TextColor3 = Theme.Dim,
		BackgroundColor3 = Theme.Element,
		Size = UDim2.new(0.5, 0, 1, 0),
		Parent = self.SubRow,
	})
	stroke(sub.Button)
	sub.Top = fadeLine(sub.Button, 0, 1)
	sub.Top.Visible = false
	sub.Page = create("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 2,
		ScrollBarImageColor3 = Theme.Accent,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Visible = false,
		Parent = window.Content,
	})
	local function column(x, offset)
		local c = create("Frame", {
			BackgroundTransparency = 1,
			Position = UDim2.new(x, offset, 0, 0),
			Size = UDim2.new(0.5, -4, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Parent = sub.Page,
		})
		create("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = c })
		return c
	end
	sub.Left = column(0, 0)
	sub.Right = column(0.5, 4)
	table.insert(self.SubTabs, sub)

	-- the sub tab buttons share the row equally
	local n = #self.SubTabs
	for _, s in ipairs(self.SubTabs) do
		s.Button.Size = UDim2.new(1 / n, -(4 * (n - 1)) / n, 1, 0)
	end
	sub.Button.MouseEnter:Connect(function()
		if self.CurrentSub ~= sub then
			tween(sub.Button, 0.12, { TextColor3 = Theme.Sub })
		end
	end)
	sub.Button.MouseLeave:Connect(function()
		if self.CurrentSub ~= sub then
			tween(sub.Button, 0.15, { TextColor3 = Theme.Dim })
		end
	end)
	sub.Button.MouseButton1Click:Connect(function()
		self.CurrentSub = sub
		closePopup()
		window:_refresh()
	end)
	if not self.CurrentSub then
		self.CurrentSub = sub
	end
	window:_refresh()
	return sub
end

function Tab:AddGroupbox(title, side, opts)
	if not self.Default then
		self.Default = self:AddSubTab("General")
	end
	return self.Default:AddGroupbox(title, side, opts)
end

-- Hides controls (and empty boxes) on the open page that do not match the search box.
function Window:_applySearch()
	local q = self.SearchBox and string.lower(self.SearchBox.Text) or ""
	local tab = self.CurrentTab
	local sub = tab and tab.CurrentSub
	if not sub then
		return
	end
	if sub.OnSearch then
		sub.OnSearch(q)
		return
	end
	for _, g in ipairs(sub.Groupboxes) do
		local titleMatch = q == "" or string.find(g.TitleLower, q, 1, true) ~= nil
		local any = titleMatch
		for _, it in ipairs(g.Items) do
			local match = titleMatch or string.find(it.text, q, 1, true) ~= nil
			it.frame.Visible = match
			if match then
				any = true
			end
		end
		g.Frame.Visible = any
	end
end

function Window:_refresh()
	for _, t in ipairs(self.Tabs) do
		local on = (t == self.CurrentTab)
		t.Button.TextColor3 = on and Theme.Text or Theme.Dim
		t.Button.BackgroundColor3 = on and Theme.Hover or Theme.Element
		t.TopLine.Visible = on
		t.SubRow.Visible = on
		for _, s in ipairs(t.SubTabs) do
			local sOn = on and s == t.CurrentSub
			if sOn and not s.Page.Visible then
				s.Page.Position = UDim2.fromOffset(0, 10)
				tween(s.Page, 0.25, { Position = UDim2.fromOffset(0, 0) }, Enum.EasingStyle.Quint)
			end
			s.Page.Visible = sOn
			s.Button.BackgroundColor3 = sOn and Theme.Hover or Theme.Element
			s.Button.TextColor3 = sOn and Theme.Text or Theme.Dim
			s.Top.Visible = sOn
		end
	end
	self:_applySearch()
end

function Window:AddTab(name)
	local tab = setmetatable({ Window = self, Name = name, SubTabs = {} }, Tab)
	tab.Button = newButton({
		Text = name,
		TextColor3 = Theme.Dim,
		BackgroundColor3 = Theme.Element,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.new(0, 0, 1, 0),
		Parent = self._tabRow,
	})
	create("UIPadding", { PaddingLeft = UDim.new(0, 13), PaddingRight = UDim.new(0, 13), Parent = tab.Button })
	stroke(tab.Button)
	tab.TopLine = fadeLine(tab.Button, 0, 1)
	tab.TopLine.Visible = false
	tab.SubRow = create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = self._subHolder,
	})
	create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 4),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = tab.SubRow,
	})
	tab.Button.MouseEnter:Connect(function()
		if self.CurrentTab ~= tab then
			tween(tab.Button, 0.12, { TextColor3 = Theme.Sub })
		end
	end)
	tab.Button.MouseLeave:Connect(function()
		if self.CurrentTab ~= tab then
			tween(tab.Button, 0.15, { TextColor3 = Theme.Dim })
		end
	end)
	tab.Button.MouseButton1Click:Connect(function()
		self.CurrentTab = tab
		closePopup()
		self:_refresh()
	end)
	table.insert(self.Tabs, tab)
	if not self.CurrentTab then
		self.CurrentTab = tab
	end
	self:_refresh()
	return tab
end

function Window:Destroy()
	self.Root:Destroy()
end

-- Collapse to just the header (and back).
function Window:SetMinimized(v)
	v = v and true or false
	if self.Minimized == v then
		return
	end
	self.Minimized = v
	closePopup()
	local root = self.Root
	if self._minLine then
		self._minLine.Visible = not v
		self._minBox.Visible = v
	end
	if v then
		self._fullHeight = root.Size.Y.Offset
		local t = tween(root, 0.28, { Size = UDim2.fromOffset(root.Size.X.Offset, HEADER + 9) }, Enum.EasingStyle.Quint)
		t.Completed:Connect(function()
			if self.Minimized then
				self._body.Visible = false
			end
		end)
	else
		self._body.Visible = true
		tween(root, 0.28, { Size = UDim2.fromOffset(root.Size.X.Offset, self._fullHeight or 620) }, Enum.EasingStyle.Quint)
	end
end

-- Collapse and destroy the window, then fire opts.OnClose.
function Window:Close()
	if self._closing then
		return
	end
	self._closing = true
	closePopup()
	local root = self.Root
	task.spawn(function()
		tween(root, 0.22, { Size = UDim2.fromOffset(root.AbsoluteSize.X, 0) }, Enum.EasingStyle.Quint, Enum.EasingDirection.In).Completed:Wait()
		root:Destroy()
		fire(self.OnClose)
	end)
end

------------------------------------------------------------------ effects: animated background, glow, blur

local Lighting = game:GetService("Lighting")

------------------------------------------------------------------ effects: animated background, glow, blur

local backgrounds = {}
local bgConn

local function ensureBackgroundLoop()
	if bgConn then
		return
	end
	local t0 = os.clock()
	bgConn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		for i = #backgrounds, 1, -1 do
			local bg = backgrounds[i]
			if not bg.holder.Parent then
				table.remove(backgrounds, i)
			else
				bg.grad.Offset = Vector2.new(((t * 0.1 + bg.phase) % 2) - 1, 0)
				for _, p in ipairs(bg.parts) do
					local y = 1 - ((t * p.speed + p.phase) % 1)
					p.frame.Position = UDim2.fromScale(p.x + math.sin(t * p.freq + p.phase * 6.28) * p.sway, y)
					local edge = math.clamp(math.min(y, 1 - y) * 6, 0, 1)
					p.frame.BackgroundTransparency = 1 - edge * 0.5
				end
			end
		end
	end)
end

-- Always-on animated background: a slow light sweep plus drifting particles.
-- It sits behind everything, so it shows in the gaps between panels.
local function attachBackground(root)
	local holder = create("Frame", {
		Name = "Background",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Parent = root,
	})
	local band = create("Frame", {
		BackgroundColor3 = Theme.Accent,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Parent = holder,
	})
	local grad = create("UIGradient", {
		Rotation = 25,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.42, 1),
			NumberSequenceKeypoint.new(0.5, 0.92),
			NumberSequenceKeypoint.new(0.58, 1),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = band,
	})
	local rng = Random.new()
	local parts = {}
	for i = 1, 16 do
		local s = rng:NextInteger(2, 3)
		parts[i] = {
			frame = create("Frame", {
				BackgroundColor3 = Theme.Accent,
				BorderSizePixel = 0,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Size = UDim2.fromOffset(s, s),
				BackgroundTransparency = 1,
				Parent = holder,
			}),
			x = rng:NextNumber(0.03, 0.97),
			speed = rng:NextNumber(0.02, 0.06),
			phase = rng:NextNumber(),
			freq = rng:NextNumber(0.4, 1.2),
			sway = rng:NextNumber(0.005, 0.02),
		}
	end
	table.insert(backgrounds, { holder = holder, grad = grad, parts = parts, phase = rng:NextNumber() * 2 })
	ensureBackgroundLoop()
	return holder
end

-- Soft accent glow around a window (stacked translucent rounded layers, no images needed).
local glows = {}
local GLOW_LAYERS = 8
local function attachGlow(root)
	local holder = create("Frame", {
		Name = "Glow",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Visible = Library.Settings.Glow,
		Parent = root.Parent,
	})
	for i = 1, GLOW_LAYERS do
		local layer = create("Frame", {
			BackgroundColor3 = Theme.Accent,
			BackgroundTransparency = 0.95,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, i * 5, 1, i * 5),
			Parent = holder,
		})
		create("UICorner", { CornerRadius = UDim.new(0, i * 3), Parent = layer })
	end
	local function sync()
		holder.AnchorPoint = root.AnchorPoint
		holder.Position = root.Position
		holder.Size = root.Size
		holder.Visible = Library.Settings.Glow and root.Visible
	end
	sync()
	root:GetPropertyChangedSignal("Position"):Connect(sync)
	root:GetPropertyChangedSignal("Size"):Connect(sync)
	root:GetPropertyChangedSignal("AnchorPoint"):Connect(sync)
	root:GetPropertyChangedSignal("Visible"):Connect(sync)
	root.Destroying:Connect(function()
		holder:Destroy()
	end)
	Library._glowOf[root] = holder
	holder.ZIndex = root.ZIndex - 1
	table.insert(glows, holder)
	return holder
end

function Library:SetGlow(on)
	Library.Settings.Glow = on and true or false
	for _, g in ipairs(glows) do
		if g.Parent then
			g.Visible = Library.Settings.Glow
		end
	end
end

-- Blurs the game behind the UI while it is open. Switch off with Library:SetBlur(false).
local function applyBlur()
	local gui = Library._gui
	local want = gui and gui.Enabled and Library.Settings.Blur
	if want then
		if not (Library._blur and Library._blur.Parent) then
			local blur = Instance.new("BlurEffect")
			blur.Name = "MontclairBlur"
			blur.Size = 0
			blur.Parent = Lighting
			Library._blur = blur
		end
		tween(Library._blur, 0.3, { Size = Library.Settings.BlurSize })
	elseif Library._blur and Library._blur.Parent then
		tween(Library._blur, 0.25, { Size = 0 })
	end
end
Library._applyBlur = applyBlur

function Library:SetBlur(on, size)
	Library.Settings.Blur = on and true or false
	if size then
		Library.Settings.BlurSize = size
	end
	applyBlur()
end

local TextService = game:GetService("TextService")

-- Animated window title. mode: "Typewriter" (default), "Wave" or "None".
-- Typewriter options (all optional, passed through CreateWindow): TypeSpeed (seconds per letter, 0.085),
-- TypeHold (seconds the finished name stays, 3), TypeLoop (false = type once and keep the cursor blinking).
local function buildTitle(parent, title, subtitle, mode, root, opts, width, height)
	opts = opts or {}
	mode = mode or "Typewriter"
	width, height = width or SIDEBAR, height or TOP
	local full = title .. subtitle

	local function measure(s)
		if s == "" then
			return 0
		end
		return TextService:GetTextSize(s, Theme.TextSize, Theme.Font, Vector2.new(1000, 100)).X
	end

	if mode == "None" then
		newLabel({
			Text = string.format('%s<font color="%s">%s</font>', title, hex(Theme.Dim), subtitle),
			RichText = true,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.fromOffset(width, height),
			Parent = parent,
		})
		return
	end

	local holder = create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(width, height),
		Parent = parent,
	})

	if mode == "Typewriter" then
		local totalW = measure(full)
		local x0 = math.floor((width - totalW) / 2)
		local label = newLabel({
			RichText = true,
			Text = "",
			Position = UDim2.fromOffset(x0, 0),
			Size = UDim2.fromOffset(totalW + 16, height),
			Parent = holder,
		})
		local cursor = create("Frame", {
			BackgroundColor3 = Theme.Accent,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, x0, 0.5, 0),
			Size = UDim2.fromOffset(1, 12),
			Parent = holder,
		})
		local count = 0
		local function render()
			local a = string.sub(title, 1, math.min(count, #title))
			local b = count > #title and string.sub(subtitle, 1, count - #title) or ""
			label.Text = a .. (b ~= "" and string.format('<font color="%s">%s</font>', hex(Theme.Dim), b) or "")
			cursor.Position = UDim2.new(0, x0 + measure(string.sub(full, 1, count)) + 1, 0.5, 0)
		end
		table.insert(Library._themeHooks, render)

		local speed = opts.TypeSpeed or 0.085
		local hold = opts.TypeHold or 3
		local loop = opts.TypeLoop ~= false
		local rng = Random.new()
		local dead = false -- children keep their parent when a window is destroyed, so watch the root instead
		root.Destroying:Connect(function()
			dead = true
		end)
		task.spawn(function()
			task.wait(0.35)
			while not dead do
				-- type the name out, one letter at a time
				for i = 1, #full do
					if dead then
						return
					end
					count = i
					cursor.Visible = true
					render()
					task.wait(math.max(0.02, speed + rng:NextNumber(-0.03, 0.04)))
				end
				-- finished: blink the cursor
				local waited = 0
				while not dead and (not loop or waited < hold) do
					cursor.Visible = not cursor.Visible
					task.wait(0.5)
					waited += 0.5
				end
				if not loop then
					return
				end
				-- delete it again, then start over
				cursor.Visible = true
				for i = #full - 1, 0, -1 do
					if dead then
						return
					end
					count = i
					render()
					task.wait(0.035)
				end
				task.wait(0.5)
			end
		end)
		return
	end

	-- "Wave": every letter bobs up and down while a colour sweeps through
	local widths, total = {}, 0
	for i = 1, #full do
		local w = measure(string.sub(full, i, i))
		widths[i] = w
		total += w
	end
	local letters = {}
	local x = (width - total) / 2
	for i = 1, #full do
		local base = (i > #title) and Theme.Dim or Theme.Text
		local l = newLabel({
			Text = string.sub(full, i, i),
			TextXAlignment = Enum.TextXAlignment.Center,
			TextColor3 = base,
			Position = UDim2.fromOffset(x, 0),
			Size = UDim2.fromOffset(widths[i], height),
			Parent = holder,
		})
		letters[i] = { label = l, base = base, x = x }
		x += widths[i]
	end

	table.insert(Library._themeHooks, function()
		for i, d in ipairs(letters) do
			d.base = (i > #title) and Theme.Dim or Theme.Text
		end
	end)
	-- Time based (not frame based), so the speed is the same at any FPS.
	local speed = opts.WaveSpeed or 4.5
	local waveHeight = opts.WaveHeight or 3
	local t0 = os.clock()
	local lastY = table.create(#letters, 0)
	local conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		for i, d in ipairs(letters) do
			local w = math.sin(t * speed - i * 0.5)
			local y = math.round(w * waveHeight)
			if y ~= lastY[i] then -- only touch Position when the pixel row changed
				lastY[i] = y
				d.label.Position = UDim2.fromOffset(d.x, y)
			end
			local k = math.max(w, 0)
			d.label.TextColor3 = d.base:Lerp(Theme.Accent, k * k * (3 - 2 * k)) -- smoothstep
		end
	end)
	root.Destroying:Connect(function()
		conn:Disconnect()
	end)
end

-- opts: Title, Subtitle, Version ("V3"), GameName (small coloured tag on the right), GameColor,
--   Size, Position, ToggleKey, TitleAnimation ("Typewriter" | "Wave" | "None"), TypeSpeed, TypeHold, TypeLoop,
--   Controls (minimize / close buttons), OnClose
function Library:CreateWindow(opts)
	opts = opts or {}
	local gui = getGui()
	local size = opts.Size or Vector2.new(563, 620)
	local title = opts.Title or "montclair"
	local subtitle = opts.Subtitle or ".solutions"
	if opts.ToggleKey then
		Library.ToggleKey = opts.ToggleKey
	end

	local self = setmetatable({ Tabs = {}, Minimized = false, OnClose = opts.OnClose }, Window)
	local root = create("Frame", {
		Name = "Window",
		ClipsDescendants = true,
		BackgroundColor3 = Theme.Background,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(size.X, size.Y),
		Position = opts.Position or UDim2.new(0.5, -size.X / 2, 0.5, -size.Y / 2),
		Parent = gui,
	})
	stroke(root, Theme.Accent) -- outer accent border
	self.Root = root
	bringToFront(root)
	attachBackground(root)
	attachGlow(root)
	do
		local finalPos = root.Position
		root.Position = finalPos + UDim2.fromOffset(0, 24)
		tween(root, 0.45, { Position = finalPos }, Enum.EasingStyle.Quint)
	end

	-- inner frame with its own thin border (the double border of the original menu)
	local inner = create("Frame", {
		Name = "Inner",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(4, 4),
		Size = UDim2.new(1, -8, 1, -8),
		Parent = root,
	})
	stroke(inner)

	-- header: version on the left, animated name in the middle, game tag on the right
	local header = create("Frame", {
		Name = "Header",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, HEADER),
		Parent = inner,
	})
	create("Frame", {
		BackgroundColor3 = Theme.Border,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, HEADER),
		Size = UDim2.new(1, 0, 0, 1),
		Parent = inner,
	})
	newLabel({
		Text = opts.Version or "V3",
		TextColor3 = Theme.Dim,
		TextSize = 12,
		Position = UDim2.fromOffset(8, 0),
		Size = UDim2.fromOffset(60, HEADER),
		Parent = header,
	})
	local titleHolder = create("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 0),
		Size = UDim2.fromOffset(240, HEADER),
		Parent = header,
	})
	buildTitle(titleHolder, title, subtitle, opts.TitleAnimation, root, opts, 240, HEADER)
	local hasControls = opts.Controls ~= false
	if opts.GameName and opts.GameName ~= "" then
		newLabel({
			Text = opts.GameName,
			TextColor3 = opts.GameColor or Theme.Accent,
			TextSize = 12,
			TextXAlignment = Enum.TextXAlignment.Right,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, hasControls and -58 or -8, 0, 0),
			Size = UDim2.fromOffset(150, HEADER),
			Parent = header,
		})
	end

	-- minimize / close buttons
	if hasControls then
		local function control(slot, hoverBg)
			return newButton({
				BackgroundColor3 = hoverBg,
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -(slot - 1) * 26, 0, 0),
				Size = UDim2.fromOffset(26, HEADER),
				ZIndex = 4,
				Parent = header,
			})
		end
		local function bar(parent, w, rot)
			return create("Frame", {
				BackgroundColor3 = Theme.Dim,
				BorderSizePixel = 0,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(w, 1),
				Rotation = rot or 0,
				ZIndex = 5,
				Parent = parent,
			})
		end
		local function hoverButton(btn, icons, hoverKey)
			btn.MouseEnter:Connect(function()
				tween(btn, 0.12, { BackgroundTransparency = 0, BackgroundColor3 = Theme[hoverKey] })
				for _, ic in ipairs(icons) do
					tween(ic, 0.12, { BackgroundColor3 = Theme.Text })
				end
			end)
			btn.MouseLeave:Connect(function()
				tween(btn, 0.15, { BackgroundTransparency = 1 })
				for _, ic in ipairs(icons) do
					tween(ic, 0.15, { BackgroundColor3 = Theme.Dim })
				end
			end)
		end
		local closeBtn = control(1, Theme.Bad)
		local minBtn = control(2, Theme.Hover)
		local x1, x2 = bar(closeBtn, 11, 45), bar(closeBtn, 11, -45)
		local line = bar(minBtn, 10)
		local box = create("Frame", {
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(9, 8),
			Visible = false,
			ZIndex = 5,
			Parent = minBtn,
		})
		stroke(box, Theme.Dim)
		hoverButton(closeBtn, { x1, x2 }, "Bad")
		hoverButton(minBtn, { line }, "Hover")
		closeBtn.MouseButton1Click:Connect(function()
			self:Close()
		end)
		minBtn.MouseButton1Click:Connect(function()
			self:SetMinimized(not self.Minimized)
		end)
		self._minLine, self._minBox = line, box
	end
	makeDraggable(header, root)

	-- body: tab row (with search), sub tab row, content
	local body = create("Frame", {
		Name = "Body",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, HEADER + 1),
		Size = UDim2.new(1, 0, 1, -(HEADER + 1)),
		Parent = inner,
	})
	self._body = body

	local tabHolder = create("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(6, 6),
		Size = UDim2.new(1, -12, 0, TABROW),
		Parent = body,
	})
	self._tabRow = create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -124, 1, 0),
		Parent = tabHolder,
	})
	create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 5),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = self._tabRow,
	})
	local searchFrame = create("Frame", {
		BackgroundColor3 = Theme.Element,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 0),
		Size = UDim2.new(0, 118, 1, 0),
		Parent = tabHolder,
	})
	stroke(searchFrame)
	self.SearchBox = create("TextBox", {
		BackgroundTransparency = 1,
		Font = Theme.Font,
		TextSize = Theme.TextSize,
		TextColor3 = Theme.Text,
		PlaceholderText = "Search..",
		PlaceholderColor3 = Theme.Dim,
		Text = "",
		ClearTextOnFocus = false,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(8, 0),
		Size = UDim2.new(1, -12, 1, 0),
		Parent = searchFrame,
	})
	self.SearchBox:GetPropertyChangedSignal("Text"):Connect(function()
		self:_applySearch()
	end)

	self._subHolder = create("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(6, 6 + TABROW + 5),
		Size = UDim2.new(1, -12, 0, SUBROW),
		Parent = body,
	})
	local contentY = 6 + TABROW + 5 + SUBROW + 6
	self.Content = create("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(6, contentY),
		Size = UDim2.new(1, -12, 1, -(contentY + 6)),
		Parent = body,
	})
	stroke(self.Content)
	create("UIPadding", {
		PaddingLeft = UDim.new(0, 6),
		PaddingRight = UDim.new(0, 6),
		PaddingTop = UDim.new(0, 6),
		PaddingBottom = UDim.new(0, 6),
		Parent = self.Content,
	})

	-- resize grip (bottom right corner)
	local grip = newButton({
		Text = "::",
		TextColor3 = Theme.Dim,
		TextSize = 11,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -2, 1, -2),
		Size = UDim2.fromOffset(16, 14),
		ZIndex = 6,
		Parent = body,
	})
	grip.InputBegan:Connect(function(i)
		if not isPress(i) then
			return
		end
		local start = UserInputService:GetMouseLocation()
		local startSize = Vector2.new(root.AbsoluteSize.X, root.AbsoluteSize.Y)
		beginDrag(function(m)
			local n = startSize + (m - start)
			n = Vector2.new(math.max(n.X, MIN_SIZE.X), math.max(n.Y, MIN_SIZE.Y))
			root.Size = UDim2.fromOffset(n.X, n.Y)
		end)
	end)

	return self
end

------------------------------------------------------------------ player list window

local thumbCache = {}
local function getThumb(userId, thumbType, thumbSize, callback)
	local key = userId .. thumbType.Name .. thumbSize.Name
	if thumbCache[key] then
		callback(thumbCache[key])
		return
	end
	task.spawn(function()
		local ok, url = pcall(function()
			return Players:GetUserThumbnailAsync(userId, thumbType, thumbSize)
		end)
		if ok and url then
			thumbCache[key] = url
			callback(url)
		end
	end)
end

local function defaultSource()
	local out = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local char = p.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		table.insert(out, {
			UserId = p.UserId,
			Name = p.Name,
			DisplayName = p.DisplayName,
			AccountAge = p.AccountAge,
			Team = p.Team and p.Team.Name or nil,
			Health = hum and hum.Health or 0,
			MaxHealth = hum and hum.MaxHealth or 100,
			Player = p,
		})
	end
	return out
end

-- Shared by the Players tab and the standalone Players window.
-- host: body (frame to fill), root (its destruction stops the updates), setCount(n), leftWidth, pad,
--       externalSearch (true = no search box of its own; the caller calls list:SetFilter(text))
local function buildPlayerList(opts, host)
	opts = opts or {}
	local relations = opts.Relations or { "Neutral", "Friend", "Enemy" }
	local relationColors = opts.RelationColors or {
		Neutral = Theme.Sub,
		Friend = Theme.Good,
		Enemy = Theme.Bad,
	}
	local source = opts.Source or defaultSource
	local LEFT = host.leftWidth or 205
	local pad = host.pad or 6
	local body, root = host.body, host.root
	local filterText = ""

	local list = { Relations = {}, Selected = nil }
	function list:GetRelation(id)
		return self.Relations[id] or relations[1]
	end

	-- left column: (search) + rows
	local left = create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(0, LEFT, 1, 0),
		Parent = body,
	})
	create("UIPadding", {
		PaddingLeft = UDim.new(0, pad),
		PaddingRight = UDim.new(0, 3),
		PaddingTop = UDim.new(0, pad),
		PaddingBottom = UDim.new(0, pad),
		Parent = left,
	})
	local search
	if not host.externalSearch then
		search = create("TextBox", {
			BackgroundColor3 = Theme.Element,
			BorderSizePixel = 0,
			Font = Theme.Font,
			TextSize = Theme.TextSize,
			TextColor3 = Theme.Text,
			PlaceholderText = "Search",
			PlaceholderColor3 = Theme.Dim,
			Text = "",
			ClearTextOnFocus = false,
			Size = UDim2.new(1, 0, 0, 20),
			Parent = left,
		})
		stroke(search)
	end
	local rowsTop = search and 26 or 0
	local rowsFrame = create("ScrollingFrame", {
		BackgroundColor3 = Theme.Panel,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, rowsTop),
		Size = UDim2.new(1, 0, 1, -rowsTop),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 2,
		ScrollBarImageColor3 = Theme.Accent,
		Parent = left,
	})
	stroke(rowsFrame)
	create("UIPadding", {
		PaddingLeft = UDim.new(0, 2),
		PaddingRight = UDim.new(0, 2),
		PaddingTop = UDim.new(0, 4),
		Parent = rowsFrame,
	})
	create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Parent = rowsFrame })

	-- right column: detail panel
	local right = create("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(LEFT, 0),
		Size = UDim2.new(1, -LEFT, 1, 0),
		Parent = body,
	})
	create("UIPadding", {
		PaddingLeft = UDim.new(0, 3),
		PaddingRight = UDim.new(0, pad),
		PaddingTop = UDim.new(0, pad),
		PaddingBottom = UDim.new(0, pad),
		Parent = right,
	})
	local panel = create("Frame", {
		BackgroundColor3 = Theme.Panel,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Parent = right,
	})
	stroke(panel)

	local headshot = create("ImageLabel", {
		BackgroundColor3 = Theme.Element,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(8, 8),
		Size = UDim2.fromOffset(48, 48),
		Parent = panel,
	})
	stroke(headshot)
	local nameLbl = newLabel({
		Position = UDim2.fromOffset(64, 9),
		Size = UDim2.new(1, -70, 0, 14),
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = panel,
	})
	local handleLbl = newLabel({
		TextColor3 = Theme.Dim,
		TextSize = 12,
		Position = UDim2.fromOffset(64, 24),
		Size = UDim2.new(1, -70, 0, 14),
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = panel,
	})
	local idLbl = newLabel({
		TextColor3 = Color3.fromRGB(75, 75, 75),
		TextSize = 11,
		Position = UDim2.fromOffset(64, 40),
		Size = UDim2.new(1, -70, 0, 14),
		Parent = panel,
	})
	create("Frame", {
		BackgroundColor3 = Theme.Border,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(8, 64),
		Size = UDim2.new(1, -16, 0, 1),
		Parent = panel,
	})
	local avatar = create("ImageLabel", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 70),
		Size = UDim2.fromOffset(165, 165),
		Parent = panel,
	})

	local stack = create("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -8),
		Size = UDim2.new(1, -16, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = panel,
	})
	create("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, Parent = stack })

	local function statRow(name, order)
		local r = create("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 15),
			LayoutOrder = order,
			Parent = stack,
		})
		newLabel({ Text = name, TextColor3 = Theme.Dim, TextSize = 12, Size = UDim2.new(0.5, 0, 1, 0), Parent = r })
		return newLabel({
			TextSize = 12,
			TextXAlignment = Enum.TextXAlignment.Right,
			Position = UDim2.fromScale(0.5, 0),
			Size = UDim2.fromScale(0.5, 1),
			Parent = r,
		})
	end
	local teamVal = statRow("Team", 1)
	local ageVal = statRow("Account", 2)
	create("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(1, 4), LayoutOrder = 3, Parent = stack })
	local healthRow = create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 15),
		LayoutOrder = 4,
		Parent = stack,
	})
	newLabel({ Text = "Health", TextColor3 = Theme.Dim, TextSize = 12, Size = UDim2.new(0.5, 0, 1, 0), Parent = healthRow })
	local healthVal = newLabel({
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Right,
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromScale(0.5, 1),
		Parent = healthRow,
	})
	local healthBar = create("Frame", {
		BackgroundColor3 = Theme.Element,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 9),
		LayoutOrder = 5,
		Parent = stack,
	})
	stroke(healthBar)
	local healthFill = create("Frame", {
		BackgroundColor3 = Theme.Good,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Parent = healthBar,
	})

	local entries = {}
	local shownId
	local lastSig = ""

	local function findEntry(id)
		for _, e in ipairs(entries) do
			if e.UserId == id then
				return e
			end
		end
	end

	local renderRows
	local relationDD = buildDropdown(stack, nil, {
		Values = relations,
		Default = relations[1],
		Callback = function(val)
			if list.Selected then
				list.Relations[list.Selected] = val
				fire(opts.OnRelationChanged, findEntry(list.Selected), val)
				renderRows()
			end
		end,
	})
	relationDD.Type = "Dropdown"
	-- dropdown was parented to the stack last; give it a layout order
	for _, c in ipairs(stack:GetChildren()) do
		if c:IsA("TextButton") then
			c.LayoutOrder = 6
		end
	end

	local btnRow = create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 22),
		LayoutOrder = 7,
		Parent = stack,
	})
	local function halfButton(text, x, offset, cbName)
		local b = newButton({
			Text = text,
			BackgroundColor3 = Theme.Element,
			Position = UDim2.new(x, offset, 0, 0),
			Size = UDim2.new(0.5, -2, 1, 0),
			Parent = btnRow,
		})
		stroke(b)
		hoverable(b, Theme.Element, Theme.Hover)
		b.MouseButton1Click:Connect(function()
			local e = findEntry(list.Selected)
			if e then
				fire(opts[cbName], e)
			end
		end)
	end
	halfButton("Spectate", 0, 0, "OnSpectate")
	halfButton("Copy name", 0.5, 2, "OnCopyName")

	local function updateDetails()
		local e = findEntry(list.Selected)
		panel.Visible = e ~= nil
		if not e then
			return
		end
		nameLbl.Text = e.DisplayName or e.Name
		handleLbl.Text = "@" .. e.Name
		idLbl.Text = "id " .. tostring(e.UserId)
		teamVal.Text = e.Team or "None"
		ageVal.Text = tostring(e.AccountAge or 0) .. " days"
		local hp = math.max(0, e.Health or 0)
		local pct = math.clamp(hp / math.max(1, e.MaxHealth or 100), 0, 1)
		local col = Theme.Bad:Lerp(Theme.Good, pct)
		healthVal.Text = tostring(math.floor(hp + 0.5))
		healthVal.TextColor3 = col
		healthFill.BackgroundColor3 = col
		healthFill.Size = UDim2.fromScale(pct, 1)
		if shownId ~= e.UserId then
			shownId = e.UserId
			headshot.Image = ""
			avatar.Image = ""
			local uid = e.UserId
			getThumb(uid, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100, function(url)
				if shownId == uid then
					headshot.Image = url
				end
			end)
			getThumb(uid, Enum.ThumbnailType.AvatarThumbnail, Enum.ThumbnailSize.Size420x420, function(url)
				if shownId == uid then
					avatar.Image = url
				end
			end)
			relationDD:Set(list:GetRelation(uid), true)
		end
	end

	renderRows = function()
		for _, c in ipairs(rowsFrame:GetChildren()) do
			if c:IsA("TextButton") then
				c:Destroy()
			end
		end
		local q = filterText
		for _, e in ipairs(entries) do
			local match = q == ""
				or string.find(string.lower(e.Name), q, 1, true)
				or string.find(string.lower(e.DisplayName or ""), q, 1, true)
			if match then
				local sel = e.UserId == list.Selected
				local row = newButton({
					BackgroundColor3 = Theme.Element,
					BackgroundTransparency = sel and 0 or 1,
					Size = UDim2.new(1, 0, 0, 18),
					Parent = rowsFrame,
				})
				newLabel({
					Text = e.Name,
					TextColor3 = sel and Theme.Text or Theme.Sub,
					Position = UDim2.fromOffset(6, 0),
					Size = UDim2.new(0.6, 0, 1, 0),
					TextTruncate = Enum.TextTruncate.AtEnd,
					Parent = row,
				})
				local rel = list:GetRelation(e.UserId)
				newLabel({
					Text = rel,
					TextColor3 = relationColors[rel] or Theme.Dim,
					TextXAlignment = Enum.TextXAlignment.Right,
					Position = UDim2.fromScale(0.6, 0),
					Size = UDim2.new(0.4, -6, 1, 0),
					Parent = row,
				})
				row.MouseButton1Click:Connect(function()
					list:Select(e.UserId)
				end)
			end
		end
	end

	function list:Select(userId)
		self.Selected = userId
		renderRows()
		updateDetails()
	end

	table.insert(Library._themeHooks, function()
		if not opts.RelationColors then
			relationColors.Neutral = Theme.Sub
			relationColors.Friend = Theme.Good
			relationColors.Enemy = Theme.Bad
		end
		renderRows()
	end)
	function list:SetFilter(q)
		filterText = string.lower(q or "")
		renderRows()
	end
	if search then
		search:GetPropertyChangedSignal("Text"):Connect(function()
			list:SetFilter(search.Text)
		end)
	end

	local acc = 1
	local conn = RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.2 then
			return
		end
		acc = 0
		local ok, new = pcall(source)
		if not ok then
			return
		end
		entries = new
		local ids = {}
		for _, e in ipairs(new) do
			ids[#ids + 1] = e.UserId
		end
		local sig = table.concat(ids, ",")
		if host.setCount then
			host.setCount(#new)
		end
		if sig ~= lastSig then
			lastSig = sig
			if not findEntry(list.Selected) then
				list.Selected = new[1] and new[1].UserId or nil
			end
			renderRows()
		end
		updateDetails()
	end)
	root.Destroying:Connect(function()
		conn:Disconnect()
	end)

	return list
end

-- A separate draggable Players window. Most menus are nicer with Window:AddPlayersTab instead.
function Library:CreatePlayerList(opts)
	opts = opts or {}
	local gui = getGui()
	local size = opts.Size or Vector2.new(445, 431)
	local LEFT = 205

	local root = create("Frame", {
		Name = "PlayerList",
		BackgroundColor3 = Theme.Background,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(size.X, size.Y),
		Position = opts.Position or UDim2.new(0.5, 8, 0.5, -size.Y / 2),
		Parent = gui,
	})
	stroke(root)
	bringToFront(root)
	attachBackground(root)
	attachGlow(root)
	do
		local finalPos = root.Position
		root.Position = finalPos + UDim2.fromOffset(0, 24)
		tween(root, 0.45, { Position = finalPos }, Enum.EasingStyle.Quint)
	end

	local header = create("Frame", {
		BackgroundColor3 = Theme.Panel,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, TOP),
		Parent = root,
	})
	create("Frame", {
		BackgroundColor3 = Theme.Accent,
		BorderSizePixel = 0,
		Position = UDim2.new(0, 0, 1, 0),
		Size = UDim2.new(1, 0, 0, 1),
		Parent = header,
	})
	newLabel({
		Text = opts.Title or "Players",
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromOffset(LEFT, TOP),
		Parent = header,
	})
	local count = newLabel({
		Text = "0",
		TextColor3 = Theme.Accent,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(LEFT, 0),
		Size = UDim2.new(1, -LEFT, 1, 0),
		Parent = header,
	})
	makeDraggable(header, root)

	local body = create("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, TOP + 1),
		Size = UDim2.new(1, 0, 1, -(TOP + 1)),
		Parent = root,
	})
	local list = buildPlayerList(opts, {
		body = body,
		root = root,
		leftWidth = LEFT,
		setCount = function(n)
			count.Text = tostring(n)
		end,
	})
	list.Root = root
	return list
end

-- Adds a tab with a searchable player list (left) and the selected player's details (right).
-- The window's own search box filters the list while this tab is open.
-- opts: Source (function returning entries), Relations, RelationColors, OnSpectate, OnCopyName,
--       OnRelationChanged, SubTabName
function Window:AddPlayersTab(name, opts)
	opts = opts or {}
	name = name or "Players"
	local tab = self:AddTab(name)
	local label = opts.SubTabName or name
	local sub = tab:AddSubTab(label)
	sub.Left:Destroy() -- this page holds the player UI instead of two columns of groupboxes
	sub.Right:Destroy()
	sub.Page.AutomaticCanvasSize = Enum.AutomaticSize.None
	sub.Page.ScrollingEnabled = false
	local list = buildPlayerList(opts, {
		body = sub.Page,
		root = self.Root,
		externalSearch = true,
		pad = 0,
		setCount = function(n)
			sub.Button.Text = string.format("%s  (%d)", label, n)
		end,
	})
	sub.OnSearch = function(q)
		list:SetFilter(q)
	end
	list.Tab = tab
	return list
end

------------------------------------------------------------------ notifications

local NOTE_TYPES = {
	Info = { key = "Accent", glyph = "i" },
	Success = { key = "Good", glyph = "+" },
	Warning = { key = "Warn", glyph = "!" },
	Error = { key = "Bad", glyph = "x" },
}
local MAX_TOASTS = 5
local liveToasts = {}

-- opts: Title, Text, Type ("Info" | "Success" | "Warning" | "Error"), Duration (seconds, 0 = stays
-- until clicked), OnClick. Hover a toast to pause its timer, click it to dismiss.
-- Returns a handle with :Dismiss().
function Library:Notify(opts)
	opts = opts or {}
	local _, overlay = getGui()
	if not (Library._notes and Library._notes.Parent) then
		Library._notes = create("Frame", {
			Name = "Notifications",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -16, 1, -16),
			Size = UDim2.fromOffset(250, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			ZIndex = 5,
			Parent = overlay,
		})
		create("UIListLayout", {
			Padding = UDim.new(0, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
			Parent = Library._notes,
		})
	end
	local kind = NOTE_TYPES[opts.Type] or NOTE_TYPES.Info
	local color = Theme[kind.key]
	local duration = opts.Duration or 4
	local sticky = duration == 0
	Library._noteId = (Library._noteId or 0) + 1

	local wrap = create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 48),
		LayoutOrder = Library._noteId,
		Parent = Library._notes,
	})
	local toast = newButton({
		BackgroundColor3 = Theme.Panel,
		Position = UDim2.new(1, 280, 0, 0),
		Size = UDim2.fromScale(1, 1),
		Parent = wrap,
	})
	stroke(toast)
	create("Frame", {
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		Size = UDim2.new(0, 2, 1, 0),
		Parent = toast,
	})
	local icon = create("Frame", {
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(12, 14),
		Size = UDim2.fromOffset(18, 18),
		Parent = toast,
	})
	create("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = icon })
	newLabel({
		Text = kind.glyph,
		TextColor3 = Color3.new(1, 1, 1),
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		Parent = icon,
	})
	newLabel({
		Text = opts.Title or "montclair.solutions",
		Position = UDim2.fromOffset(40, 7),
		Size = UDim2.new(1, -48, 0, 14),
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = toast,
	})
	newLabel({
		Text = opts.Text or "",
		TextColor3 = Theme.Dim,
		TextSize = 12,
		Position = UDim2.fromOffset(40, 23),
		Size = UDim2.new(1, -48, 0, 14),
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = toast,
	})
	local barTween
	if not sticky then
		local bar = create("Frame", {
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			Position = UDim2.new(0, 0, 1, -2),
			Size = UDim2.new(1, 0, 0, 2),
			Parent = toast,
		})
		barTween = tween(bar, duration, { Size = UDim2.new(0, 0, 0, 2) }, Enum.EasingStyle.Linear)
	end

	local dismissed, paused = false, false
	local handle = {}
	local function dismiss()
		if dismissed then
			return
		end
		dismissed = true
		for i, h in ipairs(liveToasts) do
			if h == handle then
				table.remove(liveToasts, i)
				break
			end
		end
		task.spawn(function()
			tween(toast, 0.28, { Position = UDim2.new(1, 280, 0, 0) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In).Completed:Wait()
			wrap:Destroy()
		end)
	end
	handle.Dismiss = dismiss
	table.insert(liveToasts, handle)
	while #liveToasts > MAX_TOASTS do
		liveToasts[1].Dismiss()
	end

	toast.MouseEnter:Connect(function()
		paused = true
		if barTween then
			barTween:Pause()
		end
		tween(toast, 0.12, { BackgroundColor3 = Theme.Element })
	end)
	toast.MouseLeave:Connect(function()
		paused = false
		if barTween then
			barTween:Play()
		end
		tween(toast, 0.15, { BackgroundColor3 = Theme.Panel })
	end)
	toast.MouseButton1Click:Connect(function()
		fire(opts.OnClick)
		dismiss()
	end)
	tween(toast, 0.35, { Position = UDim2.fromOffset(0, 0) }, Enum.EasingStyle.Quint)
	if not sticky then
		task.spawn(function()
			local remaining = duration
			while remaining > 0 and not dismissed do
				local dt = task.wait()
				if not paused then
					remaining -= dt
				end
			end
			dismiss()
		end)
	end
	return handle
end

------------------------------------------------------------------ watermark (fps / ping / clock)

function Library:CreateWatermark(opts)
	opts = opts or {}
	local gui = getGui()
	local Stats = game:GetService("Stats")
	local title = opts.Title or "montclair"
	local subtitle = opts.Subtitle or ".solutions"
	local dim = hex(Theme.Dim)

	local frame = create("Frame", {
		Name = "Watermark",
		BackgroundColor3 = Theme.Panel,
		BorderSizePixel = 0,
		Position = opts.Position or UDim2.fromOffset(12, 12),
		Size = UDim2.fromOffset(0, 22),
		AutomaticSize = Enum.AutomaticSize.X,
		Parent = gui,
	})
	stroke(frame)
	bringToFront(frame)
	local label = newLabel({
		RichText = true,
		Size = UDim2.new(0, 0, 1, 0),
		AutomaticSize = Enum.AutomaticSize.X,
		Parent = frame,
	})
	create("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), Parent = label })
	local line = create("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 1),
		ZIndex = 2,
		Parent = frame,
	})
	local dark = Theme.Accent:Lerp(Color3.new(0, 0, 0), 0.6)
	local grad = create("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, dark),
			ColorSequenceKeypoint.new(0.5, Theme.Accent:Lerp(Color3.new(1, 1, 1), 0.35)),
			ColorSequenceKeypoint.new(1, dark),
		}),
		Parent = line,
	})

	local function refreshWatermark()
		dim = hex(Theme.Dim)
		local d = Theme.Accent:Lerp(Color3.new(0, 0, 0), 0.6)
		grad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, d),
			ColorSequenceKeypoint.new(0.5, Theme.Accent:Lerp(Color3.new(1, 1, 1), 0.35)),
			ColorSequenceKeypoint.new(1, d),
		})
	end
	table.insert(Library._themeHooks, refreshWatermark)
	table.insert(Library._accentHooks, refreshWatermark)
	local fps, acc, t0 = 60, 1, os.clock()
	local conn = RunService.RenderStepped:Connect(function(dt)
		fps += (1 / math.max(dt, 1e-4) - fps) * 0.05
		grad.Offset = Vector2.new(((os.clock() - t0) * 0.6) % 2 - 1, 0)
		acc += dt
		if acc >= 0.5 then
			acc = 0
			local ping = "- ms"
			pcall(function()
				ping = string.format("%d ms", math.floor(Stats.Network.ServerStatsItem["Data Ping"]:GetValue() + 0.5))
			end)
			label.Text = string.format(
				'%s<font color="%s">%s</font>  <font color="%s">|</font>  %d fps  <font color="%s">|</font>  %s  <font color="%s">|</font>  %s',
				title, dim, subtitle, dim, math.floor(fps + 0.5), dim, ping, dim, os.date("%H:%M")
			)
		end
	end)
	frame.Destroying:Connect(function()
		conn:Disconnect()
	end)
	makeDraggable(frame, frame)
	return frame
end

------------------------------------------------------------------ config export / import

-- Any control created with a `Flag = "name"` option is saved / restored.
function Library:ExportConfig()
	local data = {}
	for flag, el in pairs(Library.Elements) do
		local entry = {}
		if el.Type == "ColorPicker" then
			entry.Value = el.Value:ToHex()
		elseif el.Type == "Keybind" then
			entry.Value = el.Key and el.Key.Name or nil
		else
			entry.Value = el.Value
			if el.Type == "Toggle" and el.Key then
				entry.Key = el.Key.Name
			end
		end
		data[flag] = entry
	end
	return HttpService:JSONEncode(data)
end

function Library:ImportConfig(json)
	local ok, data = pcall(function()
		return HttpService:JSONDecode(json)
	end)
	if not ok or type(data) ~= "table" then
		return false
	end
	for flag, entry in pairs(data) do
		local el = Library.Elements[flag]
		if el and type(entry) == "table" then
			if el.Type == "ColorPicker" then
				if type(entry.Value) == "string" then
					pcall(function()
						el:Set(Color3.fromHex(entry.Value))
					end)
				end
			elseif entry.Value ~= nil then
				pcall(function()
					el:Set(entry.Value)
				end)
			end
			if el.Type == "Toggle" and el.SetKey then
				el:SetKey(entry.Key)
			end
		end
	end
	return true
end

------------------------------------------------------------------ loading screen

-- Blocks until finished. opts: Title, Subtitle, Duration, Steps
function Library:ShowLoader(opts)
	opts = opts or {}
	local gui = getGui()
	local duration = opts.Duration or 2.5
	local steps = opts.Steps or { "Initializing", "Loading assets", "Building interface", "Finishing up" }

	local frame = create("CanvasGroup", {
		Name = "Loader",
		BackgroundColor3 = Theme.Background,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(300, 96),
		GroupTransparency = 1,
		Parent = gui,
	})
	stroke(frame)
	bringToFront(frame)
	local titleHolder = create("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 12),
		Size = UDim2.fromOffset(SIDEBAR, TOP),
		Parent = frame,
	})
	buildTitle(titleHolder, opts.Title or "montclair", opts.Subtitle or ".solutions", "Typewriter", frame, {})
	local status = newLabel({
		Text = steps[1] .. "...",
		TextColor3 = Theme.Dim,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, 44),
		Size = UDim2.new(1, 0, 0, 14),
		Parent = frame,
	})
	local bar = create("Frame", {
		BackgroundColor3 = Theme.Element,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(20, 68),
		Size = UDim2.new(1, -40, 0, 6),
		Parent = frame,
	})
	stroke(bar)
	local fill = create("Frame", {
		BackgroundColor3 = Theme.Accent,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(0, 1),
		Parent = bar,
	})

	tween(frame, 0.25, { GroupTransparency = 0 })
	tween(fill, duration, { Size = UDim2.fromScale(1, 1) }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	local start, last = os.clock(), nil
	while os.clock() - start < duration do
		local idx = math.min(#steps, 1 + math.floor((os.clock() - start) / duration * #steps))
		if idx ~= last then
			last = idx
			status.Text = steps[idx] .. "..."
		end
		task.wait()
	end
	status.Text = "Ready"
	task.wait(0.25)
	tween(frame, 0.3, { GroupTransparency = 1 }).Completed:Wait()
	frame:Destroy()
end

------------------------------------------------------------------ live theming

local DEFAULT_THEME = {}
for k, v in pairs(Theme) do
	if typeof(v) == "Color3" then
		DEFAULT_THEME[k] = v
	end
end

local function preset(over)
	local t = table.clone(DEFAULT_THEME)
	for k, v in pairs(over) do
		t[k] = v
	end
	return t
end

-- Keep every colour in a preset different from the others.
Library.Themes = {
	Default = preset({}),
	Midnight = preset({
		Background = Color3.fromRGB(8, 10, 18),
		Panel = Color3.fromRGB(12, 15, 26),
		Element = Color3.fromRGB(19, 23, 38),
		Hover = Color3.fromRGB(28, 34, 56),
		Border = Color3.fromRGB(36, 44, 72),
		Accent = Color3.fromRGB(80, 140, 255),
	}),
	Crimson = preset({ Accent = Color3.fromRGB(220, 60, 70) }),
	Emerald = preset({ Accent = Color3.fromRGB(55, 190, 120) }),
	Violet = preset({ Accent = Color3.fromRGB(150, 100, 235) }),
	Amber = preset({ Accent = Color3.fromRGB(235, 160, 50) }),
	Light = preset({
		Background = Color3.fromRGB(235, 235, 238),
		Panel = Color3.fromRGB(246, 246, 248),
		Element = Color3.fromRGB(224, 224, 229),
		Hover = Color3.fromRGB(210, 210, 217),
		Border = Color3.fromRGB(192, 192, 200),
		Text = Color3.fromRGB(30, 30, 34),
		Sub = Color3.fromRGB(80, 80, 88),
		Dim = Color3.fromRGB(130, 130, 140),
		Accent = Color3.fromRGB(60, 100, 220),
	}),
}
Library.ThemeNames = { "Default", "Midnight", "Crimson", "Emerald", "Violet", "Amber", "Light" }

local function themeProps(inst)
	if inst:IsA("UIStroke") then
		return { "Color" }
	end
	local list = {}
	if inst:IsA("GuiObject") then
		table.insert(list, "BackgroundColor3")
	end
	if inst:IsA("TextLabel") or inst:IsA("TextButton") or inst:IsA("TextBox") then
		table.insert(list, "TextColor3")
	end
	if inst:IsA("TextBox") then
		table.insert(list, "PlaceholderColor3")
	end
	if inst:IsA("ScrollingFrame") then
		table.insert(list, "ScrollBarImageColor3")
	end
	return list
end

-- Change any theme colours at runtime: Library:SetTheme({ Accent = Color3.fromRGB(...) }).
-- Everything already on screen is recoloured, and new controls use the new colours.
function Library:SetTheme(changes)
	if changes.Accent and Library._stopAccent then
		Library._stopAccent()
	end
	local all = Library._gui and Library._gui:GetDescendants() or {}
	-- remember which theme colour each property currently uses
	for _, d in ipairs(all) do
		if not d:GetAttribute("NoTheme") then
			for _, prop in ipairs(themeProps(d)) do
				local key = keyOf(d[prop])
				if key then
					d:SetAttribute("Theme_" .. prop, key)
				end
			end
		end
	end
	for k, v in pairs(changes) do
		if typeof(v) == "Color3" and typeof(Theme[k]) == "Color3" then
			Theme[k] = v
		end
	end
	for _, d in ipairs(all) do
		if not d:GetAttribute("NoTheme") then
			for _, prop in ipairs(themeProps(d)) do
				local key = d:GetAttribute("Theme_" .. prop)
				if key and Theme[key] then
					d[prop] = Theme[key]
				end
			end
		end
	end
	for _, hook in ipairs(Library._themeHooks) do
		pcall(hook)
	end
end

function Library:ApplyPreset(name)
	local p = Library.Themes[name]
	if p then
		Library:SetTheme(p)
	end
end

function Library:SetAccent(color)
	Library:SetTheme({ Accent = color })
end

-- Share a whole theme as a short code: Library:ExportTheme() -> "MC1-...", Library:ImportTheme(code).
local THEME_KEYS = { "Background", "Panel", "Element", "Hover", "Border", "Accent", "Text", "Sub", "Dim", "Good", "Bad", "Warn" }
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
local B64_INDEX = {}
for i = 1, #B64 do
	B64_INDEX[string.sub(B64, i, i)] = i - 1
end

local function themeChecksum(bytes)
	local s = 0
	for _, b in ipairs(bytes) do
		s = (s * 31 + b) % 64
	end
	return s
end

function Library:ExportTheme()
	local bytes = {}
	for _, key in ipairs(THEME_KEYS) do
		local c = Theme[key]
		table.insert(bytes, math.round(c.R * 255))
		table.insert(bytes, math.round(c.G * 255))
		table.insert(bytes, math.round(c.B * 255))
	end
	local out, vals = {}, {}
	for i = 1, #bytes, 3 do
		local n = bytes[i] * 65536 + bytes[i + 1] * 256 + bytes[i + 2]
		for _, shift in ipairs({ 262144, 4096, 64, 1 }) do
			local idx = (n // shift) % 64
			table.insert(out, string.sub(B64, idx + 1, idx + 1))
			table.insert(vals, idx)
		end
	end
	local cs = themeChecksum(vals)
	return "MC1-" .. table.concat(out) .. string.sub(B64, cs + 1, cs + 1)
end

function Library:ImportTheme(code)
	code = (string.gsub(tostring(code or ""), "%s", ""))
	if string.sub(code, 1, 4) ~= "MC1-" then
		return false, "Not a montclair theme code"
	end
	local body = string.sub(code, 5)
	if #body ~= #THEME_KEYS * 4 + 1 then
		return false, "Theme code is the wrong length"
	end
	local bytes, vals = {}, {}
	for i = 1, #THEME_KEYS * 4, 4 do
		local n = 0
		for j = 0, 3 do
			local v = B64_INDEX[string.sub(body, i + j, i + j)]
			if v == nil then
				return false, "Theme code has invalid characters"
			end
			n = n * 64 + v
			table.insert(vals, v)
		end
		table.insert(bytes, n // 65536)
		table.insert(bytes, (n // 256) % 256)
		table.insert(bytes, n % 256)
	end
	if B64_INDEX[string.sub(body, -1)] ~= themeChecksum(vals) then
		return false, "Theme code is damaged (checksum mismatch)"
	end
	local changes = {}
	for i, key in ipairs(THEME_KEYS) do
		local o = (i - 1) * 3
		changes[key] = Color3.fromRGB(bytes[o + 1], bytes[o + 2], bytes[o + 3])
	end
	Library:SetTheme(changes)
	return true, "Theme applied"
end

------------------------------------------------------------------ animated accent

local accentConn, accentBase

Library._stopAccent = function()
	if accentConn then
		accentConn:Disconnect()
		accentConn = nil
	end
	Library.AccentMode = "Static"
end

local function collectAccent()
	local list = {}
	if Library._gui then
		local accent = Theme.Accent
		for _, d in ipairs(Library._gui:GetDescendants()) do
			if not d:GetAttribute("NoTheme") then
				for _, prop in ipairs(themeProps(d)) do
					if d[prop] == accent then
						table.insert(list, { d, prop })
					end
				end
			end
		end
	end
	return list
end

-- mode: "Rainbow", "Gradient" (cycles through opts.Colors) or "None".
-- opts: Speed (cycles per second, default 0.12), Saturation, Value, Colors.
function Library:SetAccentAnimation(mode, opts)
	opts = opts or {}
	if mode == nil or mode == "None" or mode == "Static" then
		local base = accentBase
		Library._stopAccent()
		accentBase = nil
		if base then
			Library:SetTheme({ Accent = base })
		end
		return
	end
	if not accentBase then
		accentBase = Theme.Accent
	end
	Library._stopAccent()
	Library.AccentMode = mode
	local speed = opts.Speed or 0.12
	local sat, val = opts.Saturation or 0.6, opts.Value or 1
	local colors = opts.Colors
	if mode == "Gradient" and (not colors or #colors < 2) then
		colors = { accentBase, accentBase:Lerp(Color3.new(1, 1, 1), 0.5) }
	end
	local list, lastScan = {}, -1
	local t0 = os.clock()
	accentConn = RunService.RenderStepped:Connect(function()
		local now = os.clock()
		if now - lastScan > 0.5 then
			lastScan = now
			list = collectAccent() -- also picks up anything created since the last scan
		end
		local t = now - t0
		local c
		if mode == "Rainbow" then
			c = Color3.fromHSV((t * speed) % 1, sat, val)
		else
			local n = #colors
			local p = ((t * speed) % 1) * n
			local i = math.floor(p)
			local f = p - i
			f = f * f * (3 - 2 * f)
			c = colors[i + 1]:Lerp(colors[(i + 1) % n + 1], f)
		end
		Theme.Accent = c
		for i = 1, #list do
			local e = list[i]
			if e[1].Parent then
				e[1][e[2]] = c
			end
		end
		for _, h in ipairs(Library._accentHooks) do
			h()
		end
	end)
end

------------------------------------------------------------------ key / licence screen

-- Built-in validators. A validator is function(key) -> valid:boolean, message:string?, extra
function Library.Providers.Demo(keys)
	local set = {}
	for _, k in ipairs(keys) do
		set[string.upper(k)] = true
	end
	return function(key)
		task.wait(0.8) -- pretend to talk to a server
		if set[string.upper(key)] then
			return true, "Key accepted"
		end
		return false, "Invalid key"
	end
end

-- Luarmor, using its public SDK. Only works where game:HttpGet + loadstring exist.
-- On success the third return value is the SDK table, so you can call api.load_script().
function Library.Providers.Luarmor(scriptId)
	return function(key)
		local ok, api = pcall(function()
			return loadstring(game:HttpGet("https://sdkapi-public.luarmor.net/library.lua"))()
		end)
		if not ok or type(api) ~= "table" then
			return false, "Could not reach the licensing service"
		end
		api.script_id = scriptId
		local status = api.check_key(key)
		if status and status.code == "KEY_VALID" then
			return true, "Key valid", api
		end
		return false, (status and (status.message or status.code)) or "Invalid key"
	end
end

-- Shows a licence window and blocks until the key is accepted (returns key, extra)
-- or the window is closed (returns nil).
-- opts: Title, Subtitle, Validate, OnGetKey, GetKeyText, InitialKey, SaveKey(key), LoadKey() -> key,
--       KeyFile (read/written with readfile/writefile where the environment has them), OnClose.
function Library:ShowKeyScreen(opts)
	opts = opts or {}
	local gui = getGui()
	local validate = opts.Validate or function()
		return false, "No validator configured"
	end

	local frame = create("CanvasGroup", {
		Name = "KeyScreen",
		BackgroundColor3 = Theme.Background,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(340, 178),
		GroupTransparency = 1,
		Parent = gui,
	})
	stroke(frame)
	bringToFront(frame)
	attachBackground(frame)
	attachGlow(frame)

	local titleHolder = create("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 12),
		Size = UDim2.fromOffset(SIDEBAR, TOP),
		Parent = frame,
	})
	buildTitle(titleHolder, opts.Title or "montclair", opts.Subtitle or ".solutions", "Typewriter", frame, {})
	newLabel({
		Text = "Enter your licence key to continue",
		TextColor3 = Theme.Dim,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, 42),
		Size = UDim2.new(1, 0, 0, 14),
		Parent = frame,
	})
	local box = create("TextBox", {
		Name = "KeyBox",
		BackgroundColor3 = Theme.Element,
		BorderSizePixel = 0,
		Font = Theme.Font,
		TextSize = Theme.TextSize,
		TextColor3 = Theme.Text,
		PlaceholderText = "XXXX-XXXX-XXXX",
		PlaceholderColor3 = Theme.Dim,
		Text = "",
		ClearTextOnFocus = false,
		Position = UDim2.fromOffset(20, 66),
		Size = UDim2.new(1, -40, 0, 28),
		Parent = frame,
	})
	create("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), Parent = box })
	local boxStroke = stroke(box)
	box.Focused:Connect(function()
		tween(boxStroke, 0.15, { Color = Theme.Accent })
	end)
	box.FocusLost:Connect(function()
		tween(boxStroke, 0.2, { Color = Theme.Border })
	end)
	local status = newLabel({
		Text = "",
		TextColor3 = Theme.Dim,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, 100),
		Size = UDim2.new(1, 0, 0, 14),
		Parent = frame,
	})
	local hasGetKey = opts.OnGetKey ~= nil or opts.GetKeyText ~= nil
	local verify = newButton({
		Name = "VerifyButton",
		Text = "Verify",
		BackgroundColor3 = Theme.Accent,
		TextColor3 = Color3.new(1, 1, 1),
		Position = UDim2.fromOffset(20, 128),
		Size = hasGetKey and UDim2.new(0.5, -24, 0, 28) or UDim2.new(1, -40, 0, 28),
		Parent = frame,
	})
	local getKey
	if hasGetKey then
		getKey = newButton({
			Name = "GetKeyButton",
			Text = "Get key",
			BackgroundColor3 = Theme.Element,
			Position = UDim2.new(0.5, 4, 0, 128),
			Size = UDim2.new(0.5, -24, 0, 28),
			Parent = frame,
		})
		stroke(getKey)
		hoverable(getKey, Theme.Element, Theme.Hover)
	end
	local closeBtn = newButton({
		Name = "CloseButton",
		Text = "x",
		TextColor3 = Theme.Dim,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -4, 0, 4),
		Size = UDim2.fromOffset(22, 22),
		ZIndex = 4,
		Parent = frame,
	})
	local drag = create("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -30, 0, 40), Parent = frame })
	makeDraggable(drag, frame)

	local function setStatus(text, kind)
		status.Text = text
		status.TextColor3 = (kind == "ok" and Theme.Good) or (kind == "bad" and Theme.Bad) or Theme.Dim
	end
	local function shake()
		local base = frame.Position
		for i = 1, 6 do
			frame.Position = base + UDim2.fromOffset((i % 2 == 0 and -1 or 1) * (8 - i), 0)
			task.wait(0.035)
		end
		frame.Position = base
	end

	local finished, resultKey, resultExtra = false, nil, nil
	local busy = false
	local function submit()
		if busy then
			return
		end
		local key = string.match(box.Text, "^%s*(.-)%s*$")
		if key == "" then
			setStatus("Enter a key first", "bad")
			task.spawn(shake)
			return
		end
		busy = true
		verify.Text = "Checking"
		task.spawn(function()
			local checking = true
			task.spawn(function()
				local dots = 0
				while checking do
					dots = dots % 3 + 1
					setStatus("Checking" .. string.rep(".", dots), "dim")
					task.wait(0.3)
				end
			end)
			local ok, valid, message, extra = pcall(validate, key)
			checking = false
			if not ok then
				message = "Validation error: " .. tostring(valid)
				valid = false
			end
			if valid then
				setStatus(message or "Key accepted", "ok")
				fire(opts.SaveKey, key)
				if opts.KeyFile and typeof(writefile) == "function" then
					pcall(writefile, opts.KeyFile, key)
				end
				tween(verify, 0.25, { BackgroundColor3 = Theme.Good })
				verify.Text = "Success"
				task.wait(0.7)
				resultKey, resultExtra, finished = key, extra, true
			else
				setStatus(message or "Invalid key", "bad")
				verify.Text = "Verify"
				busy = false
				shake()
			end
		end)
	end
	verify.MouseButton1Click:Connect(submit)
	box.FocusLost:Connect(function(enter)
		if enter then
			submit()
		end
	end)
	if getKey then
		getKey.MouseButton1Click:Connect(function()
			if opts.OnGetKey then
				fire(opts.OnGetKey)
			elseif opts.GetKeyText then
				if typeof(setclipboard) == "function" then
					pcall(setclipboard, opts.GetKeyText)
					setStatus("Link copied to clipboard", "ok")
				else
					setStatus(opts.GetKeyText, "dim")
				end
			end
		end)
	end
	closeBtn.MouseButton1Click:Connect(function()
		finished = true
	end)

	-- remembered key
	local saved = opts.InitialKey
	if not saved and opts.LoadKey then
		local ok, k = pcall(opts.LoadKey)
		saved = ok and k or nil
	end
	if not saved and opts.KeyFile and typeof(isfile) == "function" and typeof(readfile) == "function" then
		local ok, k = pcall(function()
			return isfile(opts.KeyFile) and readfile(opts.KeyFile) or nil
		end)
		saved = ok and k or nil
	end
	tween(frame, 0.3, { GroupTransparency = 0 })
	if type(saved) == "string" and saved ~= "" then
		box.Text = saved
		task.delay(0.5, submit)
	end

	while not finished do
		task.wait()
	end
	local g = Library._glowOf[frame]
	if g then
		g.Visible = false
	end
	tween(frame, 0.3, { GroupTransparency = 1 }).Completed:Wait()
	frame:Destroy()
	if resultKey == nil then
		fire(opts.OnClose)
	end
	return resultKey, resultExtra
end

function Library:Unload()
	closePopup()
	if Library._gui then
		Library._gui:Destroy()
		Library._gui = nil
	end
	table.clear(Library._keybinds)
	table.clear(Library._pressBinds)
	table.clear(Library.Elements)
	table.clear(Library._themeHooks)
	table.clear(Library._accentHooks)
	Library._stopAccent()
	if Library._blur then
		Library._blur:Destroy()
		Library._blur = nil
	end
	if bgConn then
		bgConn:Disconnect()
		bgConn = nil
	end
	table.clear(backgrounds)
	table.clear(glows)
end

return Library
