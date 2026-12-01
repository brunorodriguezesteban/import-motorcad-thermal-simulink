classdef tVerifyOfflineSuites < AmbientFixTestCase
    % TVERIFYOFFLINESUITES Ambient-node fix, offline verification steps 1
    % and 2b. These tests do not need Motor-CAD.
    %
    % Step 1:  The new tReadThermalMatrixFiles and the existing
    %          test/libraries/mcadROM_lib/t*.m suites must all pass.
    % Step 2b: The existing test/models/tExampleModels suite must pass.
    %          (Step 2a, the CapMat check on the shipped models, is in
    %          tVerifyShippedModelsAmbientMask.)
    %
    % Each suite runs in its own test runner. Every one of its results is
    % written to tVerifyOfflineSuites.log in this folder. The log is
    % overwritten each time this class runs.
    %
    % Run with:
    %   runtests("tVerifyOfflineSuites")
    % or with runAmbientNodeFixVerification.

    % Copyright 2026 The MathWorks, Inc.

    properties (TestParameter)
        % Suites to run, relative to the project root. Keep this list in
        % sync with test/libraries/mcadROM_lib (see
        % testLibrarySuiteListIsComplete).
        suiteFile = struct( ...
            'tReadThermalMatrixFiles',                  "test/mcadinterface/tReadThermalMatrixFiles.m", ...
            'tCoolantHeatflowAdjustmentImplementation', "test/libraries/mcadROM_lib/tCoolantHeatflowAdjustmentImplementation.m", ...
            'tGetRCFromAB',                             "test/libraries/mcadROM_lib/tGetRCFromAB.m", ...
            'tInterpolatedStateSpaceThermalModel',      "test/libraries/mcadROM_lib/tInterpolatedStateSpaceThermalModel.m", ...
            'tLossMaps',                                "test/libraries/mcadROM_lib/tLossMaps.m", ...
            'tLossMapsWithDCV',                         "test/libraries/mcadROM_lib/tLossMapsWithDCV.m", ...
            'tPowerLossDistributor',                    "test/libraries/mcadROM_lib/tPowerLossDistributor.m", ...
            'tPowerLossDistributorImplementation',      "test/libraries/mcadROM_lib/tPowerLossDistributorImplementation.m", ...
            'tPowerLossDistributorPassiveCooling',      "test/libraries/mcadROM_lib/tPowerLossDistributorPassiveCooling.m", ...
            'tExampleModels',                           "test/models/tExampleModels.m")
    end

    methods (Static)
        function title = logTitle()
            title = "Ambient-node fix verification: offline test suites (steps 1 and 2b)";
        end
    end

    methods (Test)
        function testSuitePasses(test, suiteFile)
            % Every test in the suite must pass
            [~, name] = fileparts(suiteFile);
            test.beginTest("Suite " + name + " passes");
            test.runNestedSuite(suiteFile);
        end

        function testLibrarySuiteListIsComplete(test)
            % Every library test file must be in the suiteFile list, so
            % that a new library test is not silently left out of step 1
            test.beginTest("All test/libraries/mcadROM_lib/t*.m files are in the list");
            listing = dir(test.projectFile("test/libraries/mcadROM_lib/t*.m"));
            found = "test/libraries/mcadROM_lib/" + string({listing.name});
            listed = string(struct2cell(tVerifyOfflineSuites.suiteFileList()));
            missing = setdiff(found, listed);
            test.logLine("Found %d library test files; %d are not in the list.", ...
                numel(found), numel(missing));
            for m = missing
                test.logLine("Not in the list: %s", m);
            end
            test.verifyEmpty(missing, ...
                "Add these files to the suiteFile parameter: " + strjoin(missing, ", "));
        end
    end

    methods (Static, Access = private)
        function s = suiteFileList()
            % Same value as the suiteFile test parameter
            mc = ?tVerifyOfflineSuites;
            prop = mc.PropertyList(strcmp({mc.PropertyList.Name}, 'suiteFile'));
            s = prop.DefaultValue;
        end
    end
end
