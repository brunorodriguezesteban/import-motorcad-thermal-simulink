function results = runAmbientNodeFixVerification(mode)
    % RUNAMBIENTNODEFIXVERIFICATION Run the verification of the ambient-node
    % fix (Defect 1: Motor-CAD exports now include the ambient node).
    %
    %   results = runAmbientNodeFixVerification()            % same as "offline"
    %   results = runAmbientNodeFixVerification("offline")   % no Motor-CAD needed
    %   results = runAmbientNodeFixVerification("motorcad")  % needs Motor-CAD
    %   results = runAmbientNodeFixVerification("colleague") % used by runMotorCADVerification
    %   results = runAmbientNodeFixVerification("all")
    %
    % Classes run by each mode:
    %                                     offline  motorcad  colleague  all
    %   tVerifyOfflineSuites                 x                  x        x
    %   tVerifyShippedModelsAmbientMask      x                  x        x
    %   tVerifyMotorCADResults               x                           x
    %   tVerifyWithMotorCAD                           x                  x
    %
    %   tVerifyOfflineSuites             step 1 and 2b: tReadThermalMatrixFiles,
    %                                    test/libraries/mcadROM_lib/t*.m, and
    %                                    tExampleModels must all pass
    %   tVerifyShippedModelsAmbientMask  step 2a: CapMat(1) = 1e20 in the
    %                                    shipped models, and the new loss mask
    %                                    gives the same results as before
    %   tVerifyWithMotorCAD              step 3, needs Motor-CAD: read the
    %                                    exports, run tThermalInterface,
    %                                    regenerate and validate the ROMs.
    %                                    Normally run on a licensed computer
    %                                    through runMotorCADVerification.
    %   tVerifyMotorCADResults           step 3, offline: checks the result
    %                                    .zip files that runMotorCADVerification
    %                                    produced (put them in
    %                                    test/ambientNodeFix/motorcadResults)
    %                                    and compares the legacy and the
    %                                    ambient-included runs.
    %
    % runMotorCADVerification runs "colleague" once, then "motorcad" once
    % per installed Motor-CAD version (it sets MCAD_EXE for each one).
    %
    % Simulink and Stateflow build files go to a temporary folder in
    % tempdir during the run (long project paths break Stateflow builds).
    %
    % Each test class writes <TestClass>.log in this folder. This function
    % also writes the summary runAmbientNodeFixVerification.log (for the
    % "colleague" and "motorcad" modes: runAmbientNodeFixVerification_<mode>.log). All
    % logs are overwritten at each run.

    % Copyright 2026 The MathWorks, Inc.

    arguments
        mode (1,1) string {mustBeMember(mode, ["offline", "motorcad", "colleague", "all"])} = "offline"
    end

    import matlab.unittest.TestRunner
    import matlab.unittest.TestSuite

    thisFolder = string(fileparts(mfilename('fullpath')));
    if isempty(matlab.project.rootProject)
        openProject(fullfile(thisFolder, "..", ".."));
    end

    classes = strings(0,1);
    if ismember(mode, ["offline", "colleague", "all"])
        classes = [classes; "tVerifyOfflineSuites"; "tVerifyShippedModelsAmbientMask"];
    end
    if ismember(mode, ["motorcad", "all"])
        classes = [classes; "tVerifyWithMotorCAD"];
    end
    if ismember(mode, ["offline", "all"])
        classes = [classes; "tVerifyMotorCADResults"];
    end

    suites = cell(1, numel(classes));
    for k = 1:numel(classes)
        suites{k} = TestSuite.fromFile(fullfile(thisFolder, classes(k) + ".m"));
    end
    suite = [suites{:}];

    % Summary log (overwritten at each run). Mark it as running first, so
    % that an aborted run does not leave the summary of an older run.
    % One summary per mode, so that the "colleague" and "motorcad" runs of
    % runMotorCADVerification do not overwrite each other
    summaryName = "runAmbientNodeFixVerification.log";
    if ismember(mode, ["colleague", "motorcad"])
        summaryName = "runAmbientNodeFixVerification_" + mode + ".log";
    end
    summaryFile = fullfile(thisFolder, summaryName);
    fid = fopen(summaryFile, 'w');
    if fid >= 0
        fprintf(fid, 'Ambient-node fix verification summary\r\nMode     : %s\r\n', mode);
        fprintf(fid, 'Started  : %s\r\nResult   : RUNNING (or aborted)\r\n', ...
            string(datetime('now', 'Format', 'yyyy-MM-dd HH:mm:ss')));
        fclose(fid);
    end

    % Simulink and Stateflow build files go to a short temporary folder.
    % By default they go to the current folder, and with a long project
    % path (for example under OneDrive) the Stateflow build fails with
    % "build file name(s) exceed the Windows limit of 260 characters".
    restoreCache = useShortBuildFolder(); %#ok<NASGU>

    runner = TestRunner.withTextOutput;
    results = runner.run(suite);
    clear restoreCache

    fid = fopen(summaryFile, 'w');
    if fid < 0
        warning('Cannot write the summary log: %s', summaryFile);
        return
    end
    closer = onCleanup(@() fclose(fid));
    fprintf(fid, 'Ambient-node fix verification summary\r\n');
    fprintf(fid, 'Mode     : %s\r\n', mode);
    fprintf(fid, 'Finished : %s\r\n', string(datetime('now', 'Format', 'yyyy-MM-dd HH:mm:ss')));
    fprintf(fid, 'MATLAB   : %s\r\n\r\n', version);
    for c = classes'
        r = results(startsWith(string({results.Name}), c + "/"));
        fprintf(fid, '%-34s %3d passed, %3d failed, %3d incomplete   (details: %s.log)\r\n', ...
            c, nnz([r.Passed]), nnz([r.Failed]), nnz([r.Incomplete]), c);
    end
    fprintf(fid, '\r\n');
    for r = results(~[results.Passed])
        if r.Failed
            status = 'FAIL';
        else
            status = 'INCOMPLETE';
        end
        fprintf(fid, '[%s] %s\r\n', status, r.Name);
    end
    if all([results.Passed])
        fprintf(fid, 'Result   : PASSED\r\n');
    elseif any([results.Failed])
        fprintf(fid, 'Result   : FAILED\r\n');
    else
        fprintf(fid, 'Result   : INCOMPLETE\r\n');
    end
    fprintf('Summary written to %s\n', summaryFile);
end

function restore = useShortBuildFolder()
    % Set the Simulink cache and code generation folders to a new short
    % folder in tempdir. Deleting the returned object restores the
    % previous settings and removes the folder.
    folder = fullfile(tempdir, "ambfix_" + string(datetime('now', 'Format', 'yyyyMMdd_HHmmss')));
    old = Simulink.fileGenControl('getConfig');
    Simulink.fileGenControl('set', 'CacheFolder', char(folder), ...
        'CodeGenFolder', char(folder), 'createDir', true);
    fprintf('Simulink build files go to %s\n', folder);
    restore = onCleanup(@() restoreBuildFolder(old, folder));
end

function restoreBuildFolder(old, folder)
    try
        Simulink.fileGenControl('setConfig', 'config', old);
    catch ex
        warning('Could not restore the Simulink build folders: %s', ex.message);
    end
    try
        rmdir(folder, 's');
    catch
        % Files can still be locked; the folder is in tempdir anyway
    end
end
