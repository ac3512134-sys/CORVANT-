--!strict
--[[
	FormulaCarController.lua
	High-speed arcade-realistic Formula-style car controller for Roblox.

	Place this Script inside the car Model.
	Required descendants inside the model:
	- VehicleSeat named "VehicleSeat"
	- BasePart named "Chassis"
	- Folder named "WheelAssemblies" with FL, FR, RL, RR subfolders
	Each wheel folder must contain:
		- BasePart named "Wheel"
		- HingeConstraint named "AxleHinge"
		- Attachment named "SuspensionAttachment"
		- SpringConstraint named "SuspensionSpring"
	Optional:
	- VectorForce named "DownforceForce" parented to Chassis
	- AngularVelocity named "YawStabilizer" parented to Chassis

	The script drives the axle motors, limits steering with speed,
	adds downforce, and applies helper stabilization for predictable handling.
]]

local RunService = game:GetService("RunService")

local car = script.Parent
local seat = car:WaitForChild("VehicleSeat") :: VehicleSeat
local chassis = car:WaitForChild("Chassis") :: BasePart
local wheelAssemblies = car:WaitForChild("WheelAssemblies")

local CONFIG = {
	Units = {
		StudsPerMeter = 3.571,
	},

	Drive = {
		TopSpeedKmh = 285,
		ReverseSpeedKmh = 45,
		WheelRadius = 1.35,
		FinalDriveRatio = 3.65,
		AccelerationResponse = 3.4,
		DecelerationResponse = 5.5,
		BrakeTorque = 34000,
		CoastTorque = 2200,
		EngineTorque = 10500,
		LaunchAssistTorque = 3500,
		DifferentialBias = 0.08,
	},

	Steering = {
		MaxSteerAngleDeg = 26,
		MinSteerAngleDeg = 8,
		SteerResponse = 8,
		SteerReturnResponse = 10,
		HighSpeedStartKmh = 90,
		HighSpeedFullKmh = 240,
		AckermannFactor = 0.2,
	},

	Grip = {
		FrontLateralFriction = 2.2,
		RearLateralFriction = 2.55,
		FrontLongitudinalFriction = 1.35,
		RearLongitudinalFriction = 1.55,
	},

	Suspension = {
		TargetLength = 1.15,
		Stiffness = 42000,
		Damping = 4500,
		FreeLength = 1.35,
	},

	Aero = {
		DownforceCoefficient = 42,
		MaxDownforce = 28000,
		DragCoefficient = 0.52,
	},

	Stability = {
		YawAssist = 2200,
		YawDamping = 1300,
		AngularDamping = 1.75,
	},
}

local function clamp(value: number, minimum: number, maximum: number): number
	return math.max(minimum, math.min(maximum, value))
end

local function lerp(a: number, b: number, alpha: number): number
	return a + (b - a) * alpha
end

local function kmhToStudsPerSecond(kmh: number): number
	local metersPerSecond = kmh / 3.6
	return metersPerSecond * CONFIG.Units.StudsPerMeter
end

local function studsPerSecondToKmh(speed: number): number
	local metersPerSecond = speed / CONFIG.Units.StudsPerMeter
	return metersPerSecond * 3.6
end

local function createAttachment(parent: BasePart, name: string): Attachment
	local attachment = parent:FindFirstChild(name) :: Attachment?
	if attachment then
		return attachment
	end

	attachment = Instance.new("Attachment")
	attachment.Name = name
	attachment.Parent = parent
	return attachment
end

local function createDownforceForce(): VectorForce
	local existing = chassis:FindFirstChild("DownforceForce") :: VectorForce?
	if existing then
		return existing
	end

	local attachment = createAttachment(chassis, "DownforceAttachment")
	local force = Instance.new("VectorForce")
	force.Name = "DownforceForce"
	force.Attachment0 = attachment
	force.RelativeTo = Enum.ActuatorRelativeTo.World
	force.ApplyAtCenterOfMass = true
	force.Parent = chassis
	return force
end

local function createYawStabilizer(): AngularVelocity
	local existing = chassis:FindFirstChild("YawStabilizer") :: AngularVelocity?
	if existing then
		return existing
	end

	local attachment = createAttachment(chassis, "YawAttachment")
	local angularVelocity = Instance.new("AngularVelocity")
	angularVelocity.Name = "YawStabilizer"
	angularVelocity.Attachment0 = attachment
	angularVelocity.RelativeTo = Enum.ActuatorRelativeTo.Attachment0
	angularVelocity.MaxTorque = math.huge
	angularVelocity.AngularVelocity = Vector3.zero
	angularVelocity.Parent = chassis
	return angularVelocity
end

export type WheelData = {
	Name: string,
	Wheel: BasePart,
	AxleHinge: HingeConstraint,
	SuspensionSpring: SpringConstraint,
	SuspensionAttachment: Attachment,
	IsFront: boolean,
	IsLeft: boolean,
}

local wheels: {WheelData} = {}

local function getWheelData(name: string): WheelData
	local folder = wheelAssemblies:WaitForChild(name)
	local wheel = folder:WaitForChild("Wheel") :: BasePart
	local axle = folder:WaitForChild("AxleHinge") :: HingeConstraint
	local suspensionAttachment = folder:WaitForChild("SuspensionAttachment") :: Attachment
	local spring = folder:WaitForChild("SuspensionSpring") :: SpringConstraint

	return {
		Name = name,
		Wheel = wheel,
		AxleHinge = axle,
		SuspensionSpring = spring,
		SuspensionAttachment = suspensionAttachment,
		IsFront = string.sub(name, 1, 1) == "F",
		IsLeft = string.sub(name, 2, 2) == "L",
	}
end

for _, wheelName in ipairs({"FL", "FR", "RL", "RR"}) do
	table.insert(wheels, getWheelData(wheelName))
end

local downforceForce = createDownforceForce()
local yawStabilizer = createYawStabilizer()

for _, wheel in ipairs(wheels) do
	wheel.AxleHinge.ActuatorType = Enum.ActuatorType.Motor
	wheel.AxleHinge.MotorMaxTorque = 0
	wheel.AxleHinge.AngularVelocity = 0

	wheel.SuspensionSpring.Stiffness = CONFIG.Suspension.Stiffness
	wheel.SuspensionSpring.Damping = CONFIG.Suspension.Damping
	wheel.SuspensionSpring.FreeLength = CONFIG.Suspension.FreeLength
end

local state = {
	Throttle = 0,
	Steer = 0,
	DriveTorque = 0,
	SteerAngle = 0,
}

local topSpeed = kmhToStudsPerSecond(CONFIG.Drive.TopSpeedKmh)
local reverseSpeed = kmhToStudsPerSecond(CONFIG.Drive.ReverseSpeedKmh)
local wheelCircumference = 2 * math.pi * CONFIG.Drive.WheelRadius

local function getForwardSpeed(): number
	return chassis.CFrame.LookVector:Dot(chassis.AssemblyLinearVelocity)
end

local function getLateralSpeed(): number
	return chassis.CFrame.RightVector:Dot(chassis.AssemblyLinearVelocity)
end

local function updateInputs(deltaTime: number)
	local throttleTarget = seat.ThrottleFloat
	local steerTarget = seat.SteerFloat

	local throttleResponse = if math.abs(throttleTarget) > math.abs(state.Throttle)
		then CONFIG.Drive.AccelerationResponse
		else CONFIG.Drive.DecelerationResponse

	state.Throttle = lerp(state.Throttle, throttleTarget, clamp(deltaTime * throttleResponse, 0, 1))

	local steerResponse = if math.abs(steerTarget) > math.abs(state.Steer)
		then CONFIG.Steering.SteerResponse
		else CONFIG.Steering.SteerReturnResponse

	state.Steer = lerp(state.Steer, steerTarget, clamp(deltaTime * steerResponse, 0, 1))
end

local function updateDrive(deltaTime: number)
	local forwardSpeed = getForwardSpeed()
	local absoluteSpeed = chassis.AssemblyLinearVelocity.Magnitude
	local speedRatio = clamp(absoluteSpeed / topSpeed, 0, 1)
	local throttle = state.Throttle

	local targetTorque = 0
	local brakeTorque = 0
	local wheelTargetAngularVelocity = 0

	if throttle > 0 then
		local speedLimiter = 1 - clamp(forwardSpeed / topSpeed, 0, 1)
		targetTorque = (CONFIG.Drive.EngineTorque * throttle * speedLimiter) + (CONFIG.Drive.LaunchAssistTorque * (1 - speedRatio))
		local wheelLinearSpeed = clamp(math.max(forwardSpeed, 0), 0, topSpeed)
		wheelTargetAngularVelocity = (wheelLinearSpeed / wheelCircumference) * math.pi * 2 * CONFIG.Drive.FinalDriveRatio
	elseif throttle < 0 then
		if forwardSpeed > 8 then
			brakeTorque = CONFIG.Drive.BrakeTorque * math.abs(throttle)
		else
			local reverseLimiter = 1 - clamp(math.abs(forwardSpeed) / reverseSpeed, 0, 1)
			targetTorque = -CONFIG.Drive.EngineTorque * math.abs(throttle) * reverseLimiter * 0.6
			local wheelLinearSpeed = clamp(math.abs(math.min(forwardSpeed, 0)), 0, reverseSpeed)
			wheelTargetAngularVelocity = -(wheelLinearSpeed / wheelCircumference) * math.pi * 2 * CONFIG.Drive.FinalDriveRatio
		end
	else
		brakeTorque = CONFIG.Drive.CoastTorque
	end

	state.DriveTorque = lerp(state.DriveTorque, targetTorque, clamp(deltaTime * 4.5, 0, 1))

	for _, wheel in ipairs(wheels) do
		local torqueBias = 1
		if not wheel.IsFront then
			torqueBias += CONFIG.Drive.DifferentialBias
		end

		wheel.AxleHinge.MotorMaxTorque = math.max(math.abs(state.DriveTorque * torqueBias), brakeTorque)
		wheel.AxleHinge.AngularVelocity = wheelTargetAngularVelocity

		if brakeTorque > 0 then
			wheel.AxleHinge.AngularVelocity = 0
		end
	end
end

local function updateSteering(deltaTime: number)
	local speedKmh = studsPerSecondToKmh(chassis.AssemblyLinearVelocity.Magnitude)
	local speedAlpha = clamp(
		(speedKmh - CONFIG.Steering.HighSpeedStartKmh)
			/ (CONFIG.Steering.HighSpeedFullKmh - CONFIG.Steering.HighSpeedStartKmh),
		0,
		1
	)

	local maxAngle = lerp(CONFIG.Steering.MaxSteerAngleDeg, CONFIG.Steering.MinSteerAngleDeg, speedAlpha)
	local targetAngle = maxAngle * state.Steer
	state.SteerAngle = lerp(state.SteerAngle, targetAngle, clamp(deltaTime * CONFIG.Steering.SteerResponse, 0, 1))

	local ackermannOffset = state.SteerAngle * CONFIG.Steering.AckermannFactor
	for _, wheel in ipairs(wheels) do
		if wheel.IsFront then
			local wheelAngle = state.SteerAngle
			if state.SteerAngle > 0 then
				wheelAngle += wheel.IsLeft and ackermannOffset or -ackermannOffset
			elseif state.SteerAngle < 0 then
				wheelAngle += wheel.IsLeft and -ackermannOffset or ackermannOffset
			end
			wheel.Wheel.CFrame = CFrame.new(wheel.Wheel.Position) * (chassis.CFrame - chassis.CFrame.Position) * CFrame.Angles(0, math.rad(wheelAngle), 0)
		end
	end
end

local function updateGripAndAero()
	local linearVelocity = chassis.AssemblyLinearVelocity
	local speed = linearVelocity.Magnitude
	local speedSquared = speed * speed
	local lateralSpeed = getLateralSpeed()
	local forwardSpeed = getForwardSpeed()

	local downforce = math.min(CONFIG.Aero.DownforceCoefficient * speedSquared, CONFIG.Aero.MaxDownforce)
	downforceForce.Force = Vector3.new(0, -downforce, 0)

	local yawRate = chassis.AssemblyAngularVelocity.Y
	local desiredYaw = -lateralSpeed * 0.02
	local yawCorrection = (desiredYaw - yawRate) * CONFIG.Stability.YawAssist
	local yawDamping = -yawRate * CONFIG.Stability.YawDamping
	yawStabilizer.AngularVelocity = Vector3.new(0, (yawCorrection + yawDamping) / 1000, 0)

	local frontGrip = CONFIG.Grip.FrontLateralFriction + (downforce / CONFIG.Aero.MaxDownforce) * 0.55
	local rearGrip = CONFIG.Grip.RearLateralFriction + (downforce / CONFIG.Aero.MaxDownforce) * 0.7
	local dragForce = -linearVelocity.Unit * CONFIG.Aero.DragCoefficient * speedSquared
	if speed < 1 then
		dragForce = Vector3.zero
	end

	downforceForce.Force += dragForce
	chassis.CustomPhysicalProperties = PhysicalProperties.new(0.9, 0.3, 0.4, 1, CONFIG.Stability.AngularDamping)

	for _, wheel in ipairs(wheels) do
		wheel.Wheel.CustomPhysicalProperties = if wheel.IsFront
			then PhysicalProperties.new(1, frontGrip, CONFIG.Grip.FrontLongitudinalFriction, 1, 1)
			else PhysicalProperties.new(1, rearGrip, CONFIG.Grip.RearLongitudinalFriction, 1, 1)
	end

	if math.abs(forwardSpeed) > topSpeed then
		local overspeed = math.abs(forwardSpeed) - topSpeed
		chassis:ApplyImpulse(-chassis.CFrame.LookVector * overspeed * chassis.AssemblyMass * 0.4)
	end
end

RunService.Heartbeat:Connect(function(deltaTime)
	if not car:IsDescendantOf(workspace) then
		return
	end

	updateInputs(deltaTime)
	updateDrive(deltaTime)
	updateSteering(deltaTime)
	updateGripAndAero()
end)
