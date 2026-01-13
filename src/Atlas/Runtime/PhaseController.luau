--!strict
local Logger = require(script.Parent.Parent.Lib.Logger)
local Network = require(script.Parent.Parent.Lib.Network)
local constants = require(script.Parent.Parent.Config.Constants)
local types = require(script.Parent.Parent.Types.Atlas)

local PhaseController = {}
PhaseController.__index = PhaseController

export type PhaseControllerType = typeof(setmetatable(
	{} :: {
		_logger: Logger.LoggerType,
		_network: Network.Network,
		_setPhase: (phase: types.AtlasPhase) -> (),
		_phase: types.AtlasPhase
	},
	{} :: typeof(PhaseController)
))

--[=[
	Sets the current Atlas phase and notifies listeners.
	@param phase types.AtlasPhase -- New phase.
]=]
function PhaseController.setPhase(self: PhaseControllerType, phase: types.AtlasPhase)
	local phases = { "Boot", "Loading", "Running", "Stopping", "Stopped" }
	if not table.find(phases, phase) then
		self._logger:error("%s is not a valid Atlas phase", phase)
	end

	self._phase = phase
	self._network:DispatchNetwork(constants.STATE_NETWORK, phase)
end

--[=[
	Dispatches a load-state progress signal.
	@param signalType string -- Progress signal identifier.
	@param current number -- Current progress count.
	@param total number -- Total progress count.
	@param ... any -- Extra metadata.
]=]
function PhaseController.sendLoadStateSignal(
	self: PhaseControllerType,
	signalType: string,
	current: number,
	total: number,
	...: any
)
	self._network:DispatchNetwork(constants.LOAD_STATE_NETWORK, {
		type = signalType,
		current = current,
		total = total,
		meta = { ... },
	})
end

--[=[
	Returns the current phase
	@return types.AtlasPhase
]=]
function PhaseController.getPhase(self: PhaseControllerType): types.AtlasPhase
	return self._phase
end

--[=[
	Creates a phase controller for Atlas state changes.
	@param deps table -- Constructor dependencies.
	@return PhaseControllerType
]=]
function PhaseController.New(deps: {
	logger: Logger.LoggerType,
	network: Network.Network,
}): PhaseControllerType
	local self = setmetatable({}, PhaseController) :: PhaseControllerType

	self._logger = deps.logger
	self._network = deps.network
	self._phase = "Stopped"

	return self
end

return PhaseController
