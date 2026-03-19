# CORVANT- Formula Car Physics System

This repository now contains a high-quality Roblox Lua controller for a Formula-style open-wheel race car using modern constraints only. The system is tuned for an **arcade-realistic** feel: stable at high speed, responsive in corners, and smooth under throttle/brake transitions.

## Files

- `FormulaCarController.lua` — full vehicle controller script for Roblox Studio.

## What the controller includes

- Chassis-based vehicle model
- 4 wheels driven with `HingeConstraint` motors
- `SpringConstraint` suspension support on each corner
- `VehicleSeat` throttle and steering input
- Speed-based steering reduction
- Progressive acceleration and braking
- Aerodynamic downforce and drag
- Yaw stability assist for high-speed confidence

## Full Lua script

Use the script in `FormulaCarController.lua` directly inside your car model.

## Roblox Studio setup instructions

### 1. Build the car model

Create a car `Model` with this structure:

```text
CarModel
├─ Chassis (BasePart)
├─ VehicleSeat (VehicleSeat)
├─ WheelAssemblies (Folder)
│  ├─ FL (Folder)
│  │  ├─ Wheel (BasePart)
│  │  ├─ AxleHinge (HingeConstraint)
│  │  ├─ SuspensionAttachment (Attachment)
│  │  └─ SuspensionSpring (SpringConstraint)
│  ├─ FR (...same as FL)
│  ├─ RL (...same as FL)
│  └─ RR (...same as FL)
└─ FormulaCarController (Script)
```

### 2. Chassis

- Set `Chassis` as the main rigid body of the car.
- Keep most of the vehicle mass on the chassis, not the wheels.
- Make sure the chassis is **unanchored**.
- Set the car's `PrimaryPart` to `Chassis`.
- Put the center of mass low in the car for stability.

### 3. Wheels and hinges

For each wheel corner (`FL`, `FR`, `RL`, `RR`):

- Add a `Wheel` part.
- Add a `HingeConstraint` named `AxleHinge`.
- Configure the hinge so the wheel spins around its axle.
- The hinge should be attached between the wheel carrier/suspension assembly and the wheel.
- The controller will set the hinge `ActuatorType` to `Motor` and drive it in script.

### 4. Suspension

For each wheel corner:

- Add an `Attachment` named `SuspensionAttachment`.
- Add a `SpringConstraint` named `SuspensionSpring`.
- Connect the spring between the chassis-side attachment and the wheel-side attachment.
- Start with the script defaults for stiffness/damping, then fine tune ride height and compliance in Studio.

### 5. Seat wiring

- Add a `VehicleSeat` named exactly `VehicleSeat`.
- Position it in the cockpit.
- The script reads:
  - `VehicleSeat.ThrottleFloat`
  - `VehicleSeat.SteerFloat`

No remote events or custom input code are required.

### 6. Script placement

- Insert a normal **Server Script** into the car model.
- Paste in `FormulaCarController.lua`.
- Rename the script if you want, but keep all referenced object names the same.

## How the physics works

### 1. Acceleration

The controller does **not** jump directly to full torque.

Instead it:

- smooths the seat throttle input over time
- ramps drive torque progressively
- applies extra low-speed launch torque
- fades torque as the car approaches top speed

This gives a strong Formula-car launch feel without a harsh, twitchy start.

### 2. Max speed limiting

Top speed is controlled in two ways:

- the drive motor target fades out near the configured top speed
- an overspeed impulse softly pushes the chassis back under the cap if it exceeds the limit

That keeps the car fast, but prevents runaway wheel-motor speed.

### 3. Steering

Steering is filtered so it feels smooth rather than instant.

The controller also reduces maximum steering angle as speed rises:

- large steering angle at low speed for hairpins
- smaller steering angle at high speed for stability

A light Ackermann-style inside/outside wheel angle difference helps the car rotate more naturally.

### 4. Braking

When the player brakes:

- hinge target velocity is dropped to zero
- high motor torque resists wheel rotation
- braking is stronger than coast drag, but still controllable

If the car is already moving very slowly, reverse torque is allowed instead of full brake behavior.

### 5. Downforce

This is one of the most important parts of the system.

The script computes aerodynamic load from speed squared:

- low speed = light downforce
- high speed = strong downforce

That extra vertical load improves effective tire grip and makes the car feel planted in fast corners.

### 6. Grip and stability

The controller dynamically increases wheel friction as downforce rises.

It also adds:

- aerodynamic drag
- yaw stabilization
- angular damping

These features help prevent the car from feeling nervous or snappy at high speed while still allowing rotation in slower turns.

## Tuning guide

All tuning values are grouped in the `CONFIG` table at the top of `FormulaCarController.lua`.

### Tune speed

Main values:

- `Drive.TopSpeedKmh`
- `Drive.EngineTorque`
- `Drive.LaunchAssistTorque`
- `Drive.FinalDriveRatio`
- `Aero.DragCoefficient`

Tips:

- Increase `TopSpeedKmh` for more outright speed.
- Increase `EngineTorque` for stronger acceleration everywhere.
- Increase `LaunchAssistTorque` for better launch out of slow corners.
- Increase `DragCoefficient` if the car feels too slippery or unrealistic at very high speed.
- Raise `FinalDriveRatio` for more punch, but it may reduce the effective top-end feel.

### Tune grip

Main values:

- `Grip.FrontLateralFriction`
- `Grip.RearLateralFriction`
- `Grip.FrontLongitudinalFriction`
- `Grip.RearLongitudinalFriction`
- `Aero.DownforceCoefficient`
- `Aero.MaxDownforce`
- `Stability.YawAssist`

Tips:

- Increase `DownforceCoefficient` to make the car feel more planted at speed.
- Increase front lateral grip if the car understeers too much.
- Increase rear lateral grip if the car oversteers too much.
- Increase `YawAssist` slightly if the rear feels too lively in fast sweepers.
- Lower rear grip a little if you want more rotation on corner entry.

### Tune steering sensitivity

Main values:

- `Steering.MaxSteerAngleDeg`
- `Steering.MinSteerAngleDeg`
- `Steering.SteerResponse`
- `Steering.SteerReturnResponse`
- `Steering.HighSpeedStartKmh`
- `Steering.HighSpeedFullKmh`
- `Steering.AckermannFactor`

Tips:

- Raise `MaxSteerAngleDeg` for tighter low-speed turning.
- Lower `MinSteerAngleDeg` for more stability in fast corners.
- Raise `SteerResponse` for a sharper input feel.
- Raise `HighSpeedStartKmh` if you want full steering for longer before speed reduction begins.
- Reduce `AckermannFactor` if turn-in feels too aggressive.

## Recommended tuning workflow

1. Tune ride height and spring stiffness so the car sits correctly.
2. Tune `TopSpeedKmh` and `EngineTorque` for straight-line pace.
3. Tune downforce until high-speed corners feel planted.
4. Tune front/rear grip balance for understeer vs oversteer.
5. Tune steering reduction so the car stays controllable at maximum speed.

## Notes

- This system avoids deprecated movers like `BodyVelocity`.
- It uses constraints, `VectorForce`, `AngularVelocity`, and `RunService.Heartbeat`.
- Best results come from a well-built chassis with good mass distribution and clean attachment alignment.
