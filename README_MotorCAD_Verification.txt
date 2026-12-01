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

4. Wait until it says "Finished" (30 minutes to a few hours). Motor-CAD
   opens and closes several times; do not close it by hand.
5. Send back the .zip file whose path is shown at the end (a folder window
   opens on it). Send it whatever the result is.

At the end, the script says whether this Motor-CAD writes the NEW or the
OLD export layout. If it says OLD and you also have a newer Motor-CAD, make
the newer one the default and repeat steps 3 to 5. Send back every .zip
file.

Nothing needs to be configured. If PyMotorCAD is not installed, the script
installs it. If something cannot be fixed automatically, the script stops
with a message saying what to do.
