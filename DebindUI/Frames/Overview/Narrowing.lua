local _, DebindUI = ...;

-- The overview's search box, filter menu and sort menu. What each shows comes from Views.Narrowing, and what
-- the reader does with one is sent as a command; the lists are narrowed and ordered by the model.
local NarrowingControls = {};
DebindUI.NarrowingControls = NarrowingControls;

-- The client's own words for the first two (a word the client already has beats one we invent).
local function SortLabel(name)
	if (name == "name") then
		return HOUSING_CHEST_SORT_TYPE_ALPHABETICAL;
	elseif (name == "added") then
		return HOUSING_CHEST_SORT_TYPE_DATE_ADDED;
	end
	return DebindUI.Core.L["SORT_BY_KEY"];
end

-- A box ticked in a menu is drawn ticked at once, since the menu refreshes before the store has drawn; the
-- echo holds what was just picked until the draw that follows (Apply) takes it off. SetupMenu runs its
-- generator on the spot, before any view has been drawn, and the client runs it again at every opening: the
-- first run has nothing to list.
local function Echoed(state, name, drawn)
	if (state.echo[name] ~= nil) then
		return state.echo[name];
	end
	return drawn;
end

local function SetUpFilterMenu(overview, state, dispatch)
	overview.FilterDropdown:SetupMenu(function(_, rootDescription)
		for _, filter in ipairs(state.view and state.view.filters or {}) do
			if (filter.divider) then
				rootDescription:CreateDivider();
			else
				local name = filter.name;
				local function Checked()
					for _, now in ipairs(state.view.filters) do
						if (now.name == name) then
							return Echoed(state, name, now.checked);
						end
					end
					return false;
				end
				rootDescription:CreateCheckbox(filter.label, Checked, function()
					local checked = not Checked();
					state.echo[name] = checked;
					dispatch({ type = "OverviewFilter", name = name, checked = checked });
				end);
			end
		end
	end);
	overview.FilterDropdown:SetIsDefaultCallback(function()
		return state.view == nil or state.view.filtersAreDefault;
	end);
	overview.FilterDropdown:SetDefaultCallback(function()
		dispatch({ type = "ResetOverviewFilters" });
	end);
end

local function SetUpSortMenu(layerPanel, state, dispatch)
	layerPanel.SortDropdown:SetupMenu(function(_, rootDescription)
		for _, sort in ipairs(state.view and state.view.sorts or {}) do
			local name = sort.name;
			rootDescription:CreateRadio(SortLabel(name), function()
				if (state.sortEcho ~= nil) then
					return state.sortEcho == name;
				end
				for _, now in ipairs(state.view.sorts) do
					if (now.name == name) then
						return now.checked;
					end
				end
				return false;
			end, function()
				if (state.sortEcho ~= name) then
					state.sortEcho = name;
					dispatch({ type = "OverviewSort", sort = name });
				end
			end);
		end
	end);
end

-- A SetText of the draw is no typing (Apply sets applying) and the clear button sets "" the same way, so
-- userInput cannot tell them apart: every change that is not the draw's is the reader's. Hooked and not set:
-- the template's own scripts keep the placeholder, the magnifier and the clear button.
function NarrowingControls.Init(overview, dispatch)
	local state = { echo = {} };
	overview.narrowing = state;
	overview.SearchBox:HookScript("OnTextChanged", function(box)
		if (not state.applying) then
			dispatch({ type = "OverviewSearch", text = box:GetText() });
		end
	end);
	SetUpFilterMenu(overview, state, dispatch);
	SetUpSortMenu(overview.LayerPanel, state, dispatch);
end

function NarrowingControls.Apply(overview, view)
	local state = overview.narrowing;
	state.view = view;
	state.echo, state.sortEcho = {}, nil;
	-- Not while it has focus: the box holds what the reader is typing.
	local box = overview.SearchBox;
	if (not box:HasFocus() and box:GetText() ~= view.searchText) then
		state.applying = true;
		box:SetText(view.searchText);
		state.applying = nil;
	end
	overview.FilterDropdown:ValidateResetState();
	-- The bind mode reads the keyboard for the row under the cursor, and a box with focus would take it.
	if (view.locked ~= state.locked) then
		state.locked = view.locked;
		if (view.locked and box:HasFocus()) then
			box:ClearFocus();
		end
		box:SetEnabled(not view.locked);
		overview.FilterDropdown:SetEnabled(not view.locked);
	end
end
