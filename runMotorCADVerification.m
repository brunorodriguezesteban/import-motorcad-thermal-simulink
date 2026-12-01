function zipFile = runMotorCADVerification()
    % RUNMOTORCADVERIFICATION Verify the ambient-node fix with Motor-CAD,
    % in one step.
    %
    % Run this on a computer with Motor-CAD and a Motor-CAD license:
    %   1. Start MATLAB and go to the folder that contains this file.
    %   2. Type:  runMotorCADVerification
    %   3. When it finishes, send back the .zip file whose path it shows.
    %
    % There is nothing to configure. The function:
    %   - opens the ImportMotorCADThermalModel project
    %   - installs PyMotorCAD (ansys-motorcad-core) for MATLAB's Python if
    %     it is missing
    %   - runs the offline tests and the Motor-CAD tests
    %   - detects which Motor-CAD export layout this Motor-CAD version writes
    %   - packs all logs, plots, and results into one .zip file in the
    %     MotorCADVerificationResults folder
    %
    % It takes from 30 minutes to a few hours, depending on the computer.
    % Motor-CAD opens and closes several times; do not close it by hand.
    %
    % If more than one Motor-CAD version is installed, run it once with
    % each version (PyMotorCAD starts the default one) and send back all
    % the .zip files.

    % Copyright 2026 The MathWorks, Inc.

    rootFolder = string(fileparts(mfilename('fullpath')));
    testFolder = fullfile(rootFolder, "test", "ambientNodeFix");
    started = datetime('now');
    banner("Motor-CAD verification of the ambient-node fix");

    % 1) Project
    prj = matlab.project.rootProject;
    if isempty(prj) || string(prj.RootFolder) ~= rootFolder
        fprintf('Opening the project in %s ...\n', rootFolder);
        if ~isempty(prj)
            close(prj);
        end
        openProject(rootFolder);
    end

    % 2) PyMotorCAD
    ensurePyMotorCAD();

    % 3) Remove outputs of earlier runs, so the bundle has this run only
    for pattern = ["*.log", "*.png", "MotorCADExport_*.mat"]
        old = dir(fullfile(testFolder, pattern));
        for k = 1:numel(old)
            delete(fullfile(old(k).folder, old(k).name));
        end
    end

    % 4) Run the tests (offline + Motor-CAD)
    results = runAmbientNodeFixVerification("colleague");

    % 5) Bundle the results
    outFolder = fullfile(rootFolder, "MotorCADVerificationResults");
    [zipFile, info] = bundleMotorCADResults(results, started, outFolder);
    if isempty(info.Layouts)
        layoutTag = "not detected";
    else
        layoutTag = strjoin(info.Layouts, "+");
    end

    % 6) Tell the user what to do
    banner("Finished");
    fprintf('Tests: %d passed, %d failed, %d incomplete (Motor-CAD tests: %d of %d passed)\n', ...
        info.NumPassed, info.NumFailed, info.NumIncomplete, info.NumMotorCADPassed, info.NumMotorCADTests);
    fprintf('Motor-CAD version: %s, export layout: %s\n', info.MotorCADVersion, layoutTag);
    mcad = results(startsWith(string({results.Name}), "tVerifyWithMotorCAD/"));
    if isempty(mcad) || all([mcad.Incomplete])
        fprintf(2, ['\nThe Motor-CAD tests did not run. See the reason in ' ...
            'test/ambientNodeFix/tVerifyWithMotorCAD.log (also in the zip file).\n']);
    end
    if isequal(info.Layouts, "ambientIncluded")
        fprintf('\nThis Motor-CAD writes the NEW export layout (ambient node included):\n');
        fprintf('this is the run that verifies the fix.\n');
    elseif isequal(info.Layouts, "legacy")
        fprintf(2, ['\nThis Motor-CAD writes the OLD (legacy) export layout. The fix must also be\n' ...
            'verified with a NEW Motor-CAD version. If you have a newer Motor-CAD, make it the\n' ...
            'default and run runMotorCADVerification again.\n']);
    end
    fprintf('\nPlease send this file back (whatever the result):\n    %s\n\n', zipFile);
    if ispc
        winopen(outFolder);
    end
end

function ensurePyMotorCAD()
    % Make sure that MATLAB's Python can import ansys.motorcad.core
    pe = pyenv;
    if pe.Version == ""
        error('runMotorCADVerification:NoPython', ...
            ['MATLAB cannot find a Python installation. Install a Python version supported by ' ...
             'this MATLAB release (see https://www.mathworks.com/support/requirements/python-compatibility.html), ' ...
             'restart MATLAB, and run runMotorCADVerification again.']);
    end
    fprintf('Python %s: %s\n', pe.Version, pe.Executable);
    if canImport()
        fprintf('PyMotorCAD is installed.\n');
        return
    end

    fprintf('Installing PyMotorCAD (ansys-motorcad-core) for this Python...\n');
    cmd = sprintf('"%s" -m pip install --user --upgrade ansys-motorcad-core', pe.Executable);
    [status, out] = system(cmd);
    if status ~= 0
        error('runMotorCADVerification:PipFailed', ...
            'Could not install PyMotorCAD. Command:\n  %s\nOutput:\n%s', cmd, out);
    end

    % A new user site-packages folder is not on sys.path until Python restarts
    try
        userSite = py.importlib.import_module('site').getusersitepackages();
        sysPath = py.importlib.import_module('sys').path;
        if ~any(string(cell(sysPath)) == string(userSite))
            sysPath.append(userSite);
        end
        py.importlib.invalidate_caches();
    catch
    end
    if ~canImport()
        error('runMotorCADVerification:RestartNeeded', ...
            ['PyMotorCAD was installed, but this MATLAB session cannot load it yet. ' ...
             'Restart MATLAB and run runMotorCADVerification again.']);
    end
    fprintf('PyMotorCAD installed.\n');
end

function tf = canImport()
    try
        py.importlib.import_module('ansys.motorcad.core');
        tf = true;
    catch
        tf = false;
    end
end

function banner(text)
    line = repmat('=', 1, 72);
    fprintf('\n%s\n %s\n%s\n', line, text, line);
end
