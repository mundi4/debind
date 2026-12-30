local _, addon = ...;
local L = addon.L;
if (GetLocale() ~= "zhCN") then return end

-- 无限服每个职业只有一个专精。此文件由 TOC 在 Camelot/enUS.lua 之后加载。
L["CONDITION_SPEC"] = "职业"
L["CONDITION_SPECS"] = "职业"
L["CONDITION_SPEC_DESC"] = "选择此动作生效的职业。由于“%s”层的动作适用于任意职业，此处列出所有职业。"
L["LINE_TOOLTIP_SPEC_SPELL_NONE"] = "无。此职业没有对应法术"

L["TYPE_DISPEL"] = "驱散：诅咒、疾病"
L["TYPE_DISPEL_DESC"] = "使用本职业的法术为友方驱散诅咒或疾病。若本职业有两种对应法术，学会高等级法术后将自动使用。"
L["TYPE_DISPEL2"] = "驱散：魔法、中毒"
L["TYPE_DISPEL2_DESC"] = "使用本职业的法术为友方驱散魔法效果或解除中毒。若本职业有两种对应法术，学会高等级法术后将自动使用。"
