modifier_invoker_procast_status_resistance = class({})

function modifier_invoker_procast_status_resistance:IsHidden()
    return true
end

function modifier_invoker_procast_status_resistance:IsPurgable()
    return false
end

function modifier_invoker_procast_status_resistance:RemoveOnDeath()
    return false
end

function modifier_invoker_procast_status_resistance:DeclareFunctions()
    return {
        MODIFIER_PROPERTY_STATUS_RESISTANCE_STACKING,
    }
end

function modifier_invoker_procast_status_resistance:GetModifierStatusResistanceStacking()
    return self:GetStackCount()
end
