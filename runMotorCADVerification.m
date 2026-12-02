function zipFiles = runMotorCADVerification(motorcadExe)
    % RUNMOTORCADVERIFICATION Verify the ambient-node fix with Motor-CAD,
    % in one step.
    %
    % Run this on a computer with Motor-CAD and a Motor-CAD license:
    %   1. Start MATLAB and go to the folder that contains this file.
    %   2. Type:  runMotorCADVerification
    %   3. When it finishes, send back the .zip files whose paths it shows.
    %
    %   zipFiles = runMotorCADVerification()
    %   zipFiles = runMotorCADVerification(motorcadExe)
    %
    % There is nothing to configure. The function:
    %   - opens the ImportMotorCADThermalModel project
    %   - finds the Motor-CAD versions installed on this computer (it does
    %     not need the MOTORCAD_ACTIVEX environment variable)
    %   - installs or upgrades PyMotorCAD (ansys-motorcad-core) for
    %     MATLAB's Python if needed
    %   - runs the offline tests once
    %   - runs the Motor-CAD tests with each Motor-CAD version, newest
    %     first, until a version with the new export layout and a version
    %     with the legacy layout have passed. An error with one version
    %     does not stop the others.
    %   - packs the logs, plots, and results of each Motor-CAD version into
    %     one .zip file in the MotorCADVerificationResults folder. Zip
    %     files of earlier runs are moved to MotorCADVerificationResults/old.
    %
    % motorcadExe - (optional) Motor-CAD executable(s) to use, instead of
    %               searching the computer, for example
    %               "C:\ANSYS_Motor-CAD\2025_1_2\Motor-CAD_2025_1_2.exe"
    %
    % Each Motor-CAD version takes from 30 minutes to a few hours.
    % Motor-CAD opens and closes several times; do not close it by hand.

    % Copyright 2026 The MathWorks, Inc.

    arguments
        motorcadExe string = strings(0,1)
    end

    rootFolder = string(fileparts(mfilename('fullpath')));
    testFolder = fullfile(rootFolder, "test", "ambientNodeFix");
    outFolder = fullfile(rootFolder, "MotorCADVerificationResults");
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

    % 2) Motor-CAD versions to test (first, so that a missing Motor-CAD is
    % reported at once)
    exes = chooseMotorCAD(motorcadExe(motorcadExe ~= ""));

    % 3) PyMotorCAD
    ensurePyMotorCAD();

    % 4) Remove outputs of earlier runs, so the bundles have this run only.
    % Result .zip files of earlier runs are moved to an "old" subfolder, so
    % that only this run's files are offered to send back.
    removeOldOutputs(testFolder, ["*.log", "*.png", "MotorCADExport_*.mat"]);
    moveOldZips(outFolder);

    % 5) Offline tests, once
    banner("Offline tests");
    offlineResults = runAmbientNodeFixVerification("colleague");

    % 6) Motor-CAD tests, once per Motor-CAD version, newest first, until
    % both export layouts passed. A layout set for one version does not
    % apply to the others, so MCAD_EXPECTED_LAYOUT is cleared meanwhile.
    oldExe = getenv('MCAD_EXE');
    oldExpected = getenv('MCAD_EXPECTED_LAYOUT');
    restoreEnv = onCleanup(@() restoreEnvironment(oldExe, oldExpected));
    setenv('MCAD_EXPECTED_LAYOUT', '');
    zipFiles = strings(0,1);
    summary = strings(0,1);
    written = strings(0,1);  % layouts that a Motor-CAD version wrote
    passed = strings(0,1);   % layouts of versions whose Motor-CAD tests all passed
    for k = 1:numel(exes)
        if all(ismember(["ambientIncluded", "legacy"], passed))
            summary(end+1,1) = sprintf("  %s\n      not run: both export layouts already passed", exes(k)); %#ok<AGROW>
            continue
        end
        banner(sprintf("Motor-CAD tests %d of %d: %s", k, numel(exes), exes(k)));
        % Outputs of the previous version, including the Motor-CAD export
        % files next to the .mot files, must not be read for this one
        removeOldOutputs(testFolder, ["tVerifyWithMotorCAD.log", "runAmbientNodeFixVerification_motorcad.log", ...
            "*.png", "MotorCADExport_*.mat"]);
        removeOldOutputs(fullfile(rootFolder, "data"), ["*.cmf", "*.rmf", "*.pmf", "*.tmf", "*.nmf"]);
        setenv('MCAD_EXE', exes(k));
        mcadResults = matlab.unittest.TestResult.empty(1,0);
        runError = "";
        try
            mcadResults = runAmbientNodeFixVerification("motorcad");
        catch ex
            runError = string(ex.message);
            fprintf(2, 'The Motor-CAD tests stopped with an error: %s\n', runError);
        end
        try
            [zipFiles(end+1,1), info] = bundleMotorCADResults([offlineResults, mcadResults], ...
                started, outFolder, exes(k)); %#ok<AGROW>
        catch ex
            summary(end+1,1) = sprintf("  %s\n      ERROR: could not pack the results: %s", exes(k), ex.message); %#ok<AGROW>
            continue
        end
        written = [written; info.Layouts(:)]; %#ok<AGROW>
        if ~isempty(mcadResults) && all([mcadResults.Passed]) && runError == ""
            passed = [passed; info.Layouts(:)]; %#ok<AGROW>
        end
        summary(end+1,1) = describeRun(exes(k), info, mcadResults, runError); %#ok<AGROW>
    end

    % 7) Tell the user what to do
    banner("Finished");
    fprintf('Offline tests: %d passed, %d failed, %d incomplete\n', ...
        nnz([offlineResults.Passed]), nnz([offlineResults.Failed]), nnz([offlineResults.Incomplete]));
    fprintf('Motor-CAD versions:\n%s\n', strjoin(summary, newline));
    if ismember("ambientIncluded", passed)
        fprintf('\nA Motor-CAD version wrote the NEW export layout and all its tests passed:\n');
        fprintf('this run verifies the fix.\n');
    elseif ismember("ambientIncluded", written)
        fprintf(2, ['\nA Motor-CAD version wrote the NEW export layout, but not all its tests passed.\n' ...
            'The details are in the zip files.\n']);
    else
        fprintf(2, ['\nNo Motor-CAD version on this computer wrote the NEW export layout (ambient node\n' ...
            'included), so the fix is not verified yet. See the reasons above and in\n' ...
            'tVerifyWithMotorCAD.log in the zip files.\n']);
    end
    if isempty(zipFiles)
        fprintf(2, '\nNo zip file could be created. Please send back the folder\n    %s\n\n', testFolder);
    else
        fprintf('\nPlease send back these files (whatever the result):\n');
        fprintf('    %s\n', zipFiles);
        fprintf('\n');
        if ispc
            winopen(outFolder);
        end
    end
end

function restoreEnvironment(oldExe, oldExpected)
    setenv('MCAD_EXE', oldExe);
    setenv('MCAD_EXPECTED_LAYOUT', oldExpected);
end

function moveOldZips(outFolder)
    old = dir(fullfile(outFolder, "*.zip"));
    if isempty(old)
        return
    end
    oldFolder = fullfile(outFolder, "old");
    if ~isfolder(oldFolder)
        mkdir(oldFolder);
    end
    for k = 1:numel(old)
        movefile(fullfile(old(k).folder, old(k).name), oldFolder, 'f');
    end
end

function exes = chooseMotorCAD(exes)
    % Motor-CAD executables to test: the ones given, or all found
    if ~isempty(exes)
        missing = exes(~arrayfun(@isfile, exes));
        if ~isempty(missing)
            error('runMotorCADVerification:NoSuchFile', ...
                'This Motor-CAD executable does not exist:\n  %s', strjoin(missing, newline + "  "));
        end
        fprintf('Motor-CAD to test (given):\n');
    else
        [exes, searched] = findMotorCADExecutables();
        if isempty(exes)
            error('runMotorCADVerification:NoMotorCAD', ...
                ['Motor-CAD was not found on this computer. Places searched:\n  %s\n\n' ...
                 'If Motor-CAD is installed, run this function with the path of its executable, ' ...
                 'for example:\n  runMotorCADVerification("C:\\ANSYS_Motor-CAD\\2025_1_2\\Motor-CAD_2025_1_2.exe")'], ...
                strjoin(searched, newline + "  "));
        end
        fprintf('Motor-CAD versions found, newest first:\n');
    end
    fprintf('    %s\n', exes);
end

function s = describeRun(exe, info, mcadResults, runError)
    if isempty(info.Layouts)
        layout = "not detected";
    elseif isequal(info.Layouts, "ambientIncluded")
        layout = "NEW (ambient included)";
    elseif isequal(info.Layouts, "legacy")
        layout = "OLD (legacy)";
    else
        layout = strjoin(info.Layouts, "+");
    end
    s = sprintf("  %s\n      version %s, export layout %s, Motor-CAD tests %d of %d passed", ...
        exe, info.MotorCADVersion, layout, nnz([mcadResults.Passed]), numel(mcadResults));
    if runError ~= ""
        s = s + newline + "      ERROR: " + runError;
    elseif isempty(mcadResults) || all([mcadResults.Incomplete])
        s = s + newline + "      the Motor-CAD tests did not run: see tVerifyWithMotorCAD.log in the zip file";
    end
end

function removeOldOutputs(folder, patterns)
    for pattern = patterns
        old = dir(fullfile(folder, pattern));
        for k = 1:numel(old)
            delete(fullfile(old(k).folder, old(k).name));
        end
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
    state = pyMotorCADState();
    if state == "ok"
        fprintf('PyMotorCAD is installed.\n');
        return
    elseif state == "tooOld"
        fprintf('PyMotorCAD is too old (it has no set_motorcad_exe). Upgrading it...\n');
    else
        fprintf('Installing PyMotorCAD (ansys-motorcad-core) for this Python...\n');
    end
    userFlag = '--user ';
    try
        sys = py.importlib.import_module('sys');
        if string(char(py.str(sys.prefix))) ~= string(char(py.str(sys.base_prefix)))
            userFlag = ''; % virtual environment: --user is not allowed
        end
    catch
    end
    cmd = sprintf('"%s" -m pip install %s--upgrade ansys-motorcad-core', pe.Executable, userFlag);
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
    state = pyMotorCADState();
    if state == "tooOld" && ~isLoaded()
        error('runMotorCADVerification:NoSetExe', ...
            ['PyMotorCAD was upgraded, but it still has no set_motorcad_exe function, so this ' ...
             'script cannot choose the Motor-CAD executable. Please report this, with the ' ...
             'PyMotorCAD version (pip show ansys-motorcad-core).']);
    elseif state ~= "ok"
        error('runMotorCADVerification:RestartNeeded', ...
            ['PyMotorCAD was installed, but this MATLAB session cannot load it yet. ' ...
             'Restart MATLAB and run runMotorCADVerification again.']);
    end
    fprintf('PyMotorCAD installed.\n');
end

function state = pyMotorCADState()
    % "ok", "missing", or "tooOld" (no set_motorcad_exe). The check reads
    % the installed source instead of importing ansys.motorcad.core, so
    % that an old version is not loaded into this MATLAB session before it
    % is upgraded.
    state = "missing";
    try
        if isLoaded()
            % Already loaded in this session
            if py.hasattr(py.operator.getitem(py.sys.modules, 'ansys.motorcad.core'), 'set_motorcad_exe')
                state = "ok";
            else
                state = "tooOld";
            end
            return
        end
        spec = py.importlib.util.find_spec('ansys.motorcad.core');
        if isa(spec, 'py.NoneType')
            return
        end
        locations = cell(py.list(spec.submodule_search_locations));
        sources = dir(fullfile(string(char(py.str(locations{1}))), "*.py"));
        state = "tooOld";
        for k = 1:numel(sources)
            if contains(fileread(fullfile(sources(k).folder, sources(k).name)), "def set_motorcad_exe")
                state = "ok";
                break
            end
        end
    catch
        % ansys or ansys.motorcad is not installed
    end
end

function tf = isLoaded()
    tf = logical(py.operator.contains(py.sys.modules, 'ansys.motorcad.core'));
end

function banner(text)
    line = repmat('=', 1, 72);
    fprintf('\n%s\n %s\n%s\n', line, text, line);
end
