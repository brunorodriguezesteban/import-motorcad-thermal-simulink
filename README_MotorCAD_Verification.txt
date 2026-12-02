Motor-CAD verification of the ambient-node fix
=============================================

You need: MATLAB (R2021b or later) with Simulink, Simscape, Simscape
Electrical, Simscape Fluids, Control System Toolbox, and Motor Control
Blockset; Python (a version supported by your MATLAB release); and Motor-CAD
with a license. The most important run is with a NEW Motor-CAD version
(the latest you have); a run with an older version is also useful.

1. Unzip this folder anywhere on your computer.
2. Start MATLAB and go to the unzipped folder (the one with this file).
3. In the MATLAB Command Window, type:

       runMotorCADVerification

4. Wait until it says "Finished". Each Motor-CAD version takes from 30
   minutes to a few hours. Motor-CAD opens and closes several times; do not
   close it by hand.
5. Send back the .zip files whose paths are shown at the end (a folder
   window opens on them). Send them whatever the result is.

Nothing needs to be configured:
- If PyMotorCAD is not installed, or is too old, the script installs it.
- The script finds the Motor-CAD versions installed on the computer (the
  MOTORCAD_ACTIVEX setting is not needed) and tests them, newest first,
  until both the NEW and the OLD export layouts have passed. It makes one
  .zip file per Motor-CAD version. Zip files from earlier runs are moved to
  the "old" subfolder, so send only the ones in the folder that opens.
- Simulink build files go to a temporary folder, so a long folder path (for
  example under OneDrive) is not a problem.

If the script says that Motor-CAD was not found but Motor-CAD is installed,
run it with the path of the Motor-CAD executable, for example:

       runMotorCADVerification("C:\ANSYS_Motor-CAD\2025_1_2\Motor-CAD_2025_1_2.exe")
