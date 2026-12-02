classdef tVerifyMotorCADResults < AmbientFixTestCase
    % TVERIFYMOTORCADRESULTS Ambient-node fix, verification step 3, offline
    % part. These tests do not need Motor-CAD.
    %
    % They check the result files that runMotorCADVerification produced on
    % a computer with Motor-CAD. Put the returned .zip files, unchanged, in
    %   test/ambientNodeFix/motorcadResults
    % and run this class (it is part of runAmbientNodeFixVerification
    % "offline").
    %
    % A run counts as "new Motor-CAD" when its exports have the
    % ambient-included layout, and as "legacy Motor-CAD" when they have the
    % legacy layout. The layout is detected from the files Motor-CAD wrote,
    % so it does not depend on the version number being reported.
    %
    % Tests:
    %   testEachRunPassed           Every returned run passed all its tests
    %                               and has a single layout. Its Motor-CAD
    %                               log is copied into this log.
    %   testNewMotorCADRunPassed    REQUIRED: at least one run with a new
    %                               Motor-CAD passed. FAILS until there is
    %                               one.
    %   testLegacyMotorCADRunPassed Recommended: at least one run with a
    %                               legacy Motor-CAD passed. Incomplete until
    %                               there is one.
    %   testLayoutSnapshotsAgree    For each .mot file, the legacy and the
    %                               new Motor-CAD export the same nodes. The
    %                               values are compared and logged only.
    %
    % Without any results, testNewMotorCADRunPassed fails and the other
    % tests are Incomplete.
    % Results go to tVerifyMotorCADResults.log in this folder, overwritten
    % at each run.

    % Copyright 2026 The MathWorks, Inc.

    properties (TestParameter)
        model = {'e5_IM_HWJ', 'e8_IPMSM_HWJandVent'}
    end

    properties (Constant)
        FreeNodeTemp = -10000000
        Layouts = ["legacy", "ambientIncluded"]
    end

    properties (SetAccess = private)
        Runs struct = struct('ZipFile', {}, 'Folder', {}, 'Info', {}, 'Finished', {})
        ResultsFolder (1,1) string = ""
    end

    methods (Static)
        function title = logTitle()
            title = "Ambient-node fix verification: Motor-CAD results returned by runMotorCADVerification (step 3)";
        end
    end

    methods (TestClassSetup)
        function readResultZips(test)
            test.ResultsFolder = fullfile(string(fileparts(mfilename('fullpath'))), "motorcadResults");
            log = test.TestLog;
            log.line("Results folder: %s", test.ResultsFolder);
            zips = dir(fullfile(test.ResultsFolder, "*.zip"));
            if isempty(zips)
                log.line("No result .zip files yet. Ask a colleague with a Motor-CAD license to run");
                log.line("runMotorCADVerification and put the returned .zip files in this folder.");
                return
            end
            tmp = test.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            runs = test.Runs;
            for k = 1:numel(zips)
                zipFile = string(fullfile(zips(k).folder, zips(k).name));
                folder = fullfile(tmp.Folder, "run" + k);
                unzip(zipFile, folder);
                infoFile = fullfile(folder, "runInfo.json");
                if ~isfile(infoFile)
                    log.line("Skipping %s: no runInfo.json (not produced by runMotorCADVerification).", zips(k).name);
                    continue
                end
                info = jsondecode(fileread(infoFile));
                % jsondecode returns a char vector for a one-element list
                % and a cell array for longer lists
                info.Layouts = toStringList(info.Layouts);
                info.NotPassed = toStringList(info.NotPassed);
                runs(end+1) = struct('ZipFile', zipFile, 'Folder', string(folder), ...
                    'Info', info, 'Finished', datetime(info.Finished)); %#ok<AGROW>
                log.line("Found %s: host %s, Motor-CAD %s, layout %s, finished %s", ...
                    zips(k).name, string(info.Host), string(info.MotorCADVersion), ...
                    strjoin(string(info.Layouts), "+"), string(info.Finished));
            end
            test.Runs = runs;
        end
    end

    methods (Test)
        function testEachRunPassed(test)
            test.beginTest("Every Motor-CAD run passed");
            test.assumeNotEmptyRuns();
            for r = test.Runs
                info = r.Info;
                [~, name, ext] = fileparts(r.ZipFile);
                test.logLine("");
                test.logLine("=== %s%s ===", name, ext);
                test.logLine("Host %s, user %s, MATLAB %s", string(info.Host), string(info.User), string(info.MATLAB));
                test.logLine("Motor-CAD %s, layout %s, %s to %s", string(info.MotorCADVersion), ...
                    strjoin(string(info.Layouts), "+"), string(info.Started), string(info.Finished));
                if isfield(info, 'MotorCADExe')
                    test.logLine("Motor-CAD executable: %s", string(info.MotorCADExe));
                end
                test.logLine("All tests: %d passed, %d failed, %d incomplete; Motor-CAD tests: %d of %d passed", ...
                    info.NumPassed, info.NumFailed, info.NumIncomplete, info.NumMotorCADPassed, info.NumMotorCADTests);
                notPassed = string(info.NotPassed);
                for n = notPassed(:)'
                    test.logLine("  not passed: %s", n);
                end
                mcadLog = fullfile(r.Folder, "tVerifyWithMotorCAD.log");
                if isfile(mcadLog)
                    test.logLine("--- tVerifyWithMotorCAD.log from that run ---");
                    test.logLine("%s", strtrim(string(fileread(mcadLog))));
                    test.logLine("--- end of tVerifyWithMotorCAD.log ---");
                end

                id = name + ext + ": ";
                test.verifyGreaterThan(info.NumMotorCADTests, 0, id + "the Motor-CAD tests did not run.");
                test.verifyEqual(info.NumMotorCADPassed, info.NumMotorCADTests, ...
                    id + "not all Motor-CAD tests passed (see the log above).");
                test.verifyEqual(info.NumFailed, 0, id + "some tests failed.");
                test.verifyEqual(info.NumIncomplete, 0, id + "some tests were skipped.");
                test.verifyNumElements(info.Layouts, 1, id + ...
                    "expected exactly one export layout (both .mot files must give the same layout).");
            end
        end

        function testNewMotorCADRunPassed(test)
            % REQUIRED. The fix targets the new Motor-CAD export, so the
            % verification is not complete without a passing run on a
            % Motor-CAD version that writes the ambient-included layout.
            % This test FAILS (it is not skipped) while no such run exists.
            test.beginTest("A new Motor-CAD (ambient-included exports) run passed  [required]");
            [passing, withLayout] = test.runsWithLayout("ambientIncluded");
            test.logRunsWithLayout("ambientIncluded", passing, withLayout);
            test.verifyNotEmpty(withLayout, ...
                "Not verified with a new Motor-CAD: no result has the ambient-included export layout. " + ...
                "Ask a colleague with a new Motor-CAD to run runMotorCADVerification and put the .zip in " + ...
                test.ResultsFolder);
            if ~isempty(withLayout)
                test.verifyNotEmpty(passing, ...
                    "There are new Motor-CAD results, but none of those runs passed all its tests.");
            end
        end

        function testLegacyMotorCADRunPassed(test)
            % Recommended. Checks that the legacy layout still works.
            % Skipped (Incomplete) while no legacy run exists, failed if a
            % legacy run did not pass.
            test.beginTest("A legacy Motor-CAD (pre-2025 exports) run passed  [recommended]");
            [passing, withLayout] = test.runsWithLayout("legacy");
            test.logRunsWithLayout("legacy", passing, withLayout);
            test.assumeNotEmpty(withLayout, "No result from a legacy Motor-CAD yet.");
            test.verifyNotEmpty(passing, ...
                "There are legacy Motor-CAD results, but none of those runs passed all its tests.");
        end

        function testLayoutSnapshotsAgree(test, model)
            test.beginTest(model + ": legacy and new Motor-CAD export the same nodes");
            test.assumeNotEmptyRuns();
            [oldFile, oldRun] = test.latestSnapshot(model, "legacy");
            [newFile, newRun] = test.latestSnapshot(model, "ambientIncluded");
            test.logLine("Legacy snapshot          : %s", describeSnapshot(oldFile, oldRun));
            test.logLine("Ambient-included snapshot: %s", describeSnapshot(newFile, newRun));
            test.assumeTrue(oldFile ~= "" && newFile ~= "", ...
                'Results from both a legacy and a new Motor-CAD are needed.');

            old = load(oldFile);
            new = load(newFile);
            test.logLine("Legacy           : Motor-CAD %s, %d nodes", old.MotorCADVersion, numel(old.McadIdxes));
            test.logLine("Ambient-included : Motor-CAD %s, %d nodes", new.MotorCADVersion, numel(new.McadIdxes));

            test.verifyEqual(numel(new.McadIdxes), numel(old.McadIdxes), ...
                'Both Motor-CAD versions must export the same number of nodes.');
            onlyOld = setdiff(old.McadIdxes, new.McadIdxes);
            onlyNew = setdiff(new.McadIdxes, old.McadIdxes);
            test.logLine("Motor-CAD indices only in legacy          : %s", mat2str(onlyOld'));
            test.logLine("Motor-CAD indices only in ambient-included: %s", mat2str(onlyNew'));
            test.verifyEmpty([onlyOld; onlyNew], 'Both Motor-CAD versions must export the same nodes.');

            % Informational: how much the values differ (not verified,
            % because a newer Motor-CAD can compute different values)
            [common, iOld, iNew] = intersect(old.McadIdxes, new.McadIdxes);
            isFree = old.TempMat(iOld) == test.FreeNodeTemp & new.TempMat(iNew) == test.FreeNodeTemp;
            capRel = abs(new.CapMat(iNew(isFree)) - old.CapMat(iOld(isFree))) ./ max(abs(old.CapMat(iOld(isFree))), eps);
            Rold = old.ResMat(iOld, iOld);
            Rnew = new.ResMat(iNew, iNew);
            isLink = Rold < 1e8 & Rnew < 1e8 & ~eye(numel(common));
            resRel = abs(Rnew(isLink) - Rold(isLink)) ./ max(abs(Rold(isLink)), eps);
            test.logLine("Info: max relative CapMat difference (free nodes): %.3g", maxOrZero(capRel));
            test.logLine("Info: max relative ResMat difference (links)     : %.3g", maxOrZero(resRel));
            test.logLine("Info: ResMat links differing by more than 1%%    : %d of %d", nnz(resRel > 0.01), numel(resRel));
            test.logLine("Info: ResMat asymmetry, legacy / ambient-included: %.3g / %.3g", ...
                asymmetry(Rold), asymmetry(Rnew));
        end
    end

    methods (Access = private)
        function assumeNotEmptyRuns(test)
            if isempty(test.Runs)
                test.logLine("SKIPPED: no Motor-CAD results in %s yet.", test.ResultsFolder);
            end
            test.assumeNotEmpty(test.Runs, "No Motor-CAD results yet in " + test.ResultsFolder);
        end

        function [passing, withLayout] = runsWithLayout(test, layout)
            % Runs whose exports had this layout, and those of them that
            % passed every test (with at least one Motor-CAD test run)
            withLayout = test.Runs([]);
            passing = test.Runs([]);
            for r = test.Runs
                if ~isequal(r.Info.Layouts, layout)
                    continue
                end
                withLayout(end+1) = r; %#ok<AGROW>
                i = r.Info;
                if i.NumMotorCADTests > 0 && i.NumMotorCADPassed == i.NumMotorCADTests ...
                        && i.NumFailed == 0 && i.NumIncomplete == 0
                    passing(end+1) = r; %#ok<AGROW>
                end
            end
        end

        function logRunsWithLayout(test, layout, passing, withLayout)
            test.logLine("Results in %s: %d", test.ResultsFolder, numel(test.Runs));
            test.logLine("Runs with the %s layout: %d (%d passed)", layout, numel(withLayout), numel(passing));
            for r = withLayout
                [~, name, ext] = fileparts(r.ZipFile);
                test.logLine("  %s%s: Motor-CAD %s, host %s, %s, passed=%d", name, ext, ...
                    string(r.Info.MotorCADVersion), string(r.Info.Host), string(r.Info.Finished), ...
                    any(arrayfun(@(p) p.ZipFile == r.ZipFile, passing)));
            end
        end

        function [file, run] = latestSnapshot(test, model, layout)
            % Snapshot of the most recent run that produced this layout
            file = "";
            run = [];
            for r = test.Runs
                f = fullfile(r.Folder, "MotorCADExport_" + model + "_" + layout + ".mat");
                if isfile(f) && (isempty(run) || r.Finished > run.Finished)
                    file = f;
                    run = r;
                end
            end
        end
    end
end

function s = toStringList(x)
    % Column string array from a decoded JSON list (char, cell, or empty)
    if isempty(x)
        s = strings(0,1);
    elseif ischar(x)
        s = string(x);
    else
        s = string(x(:));
    end
end

function s = describeSnapshot(file, run)
    if file == ""
        s = "(none)";
    else
        [~, name, ext] = fileparts(run.ZipFile);
        s = "from " + name + ext;
    end
end

function m = maxOrZero(x)
    if isempty(x)
        m = 0;
    else
        m = max(x);
    end
end

function a = asymmetry(R)
    % Largest relative difference between R(i,j) and R(j,i) over linked pairs
    isLink = R < 1e8 & R.' < 1e8 & ~eye(size(R));
    d = abs(R - R.') ./ max(abs(R), eps);
    a = maxOrZero(d(isLink));
end
