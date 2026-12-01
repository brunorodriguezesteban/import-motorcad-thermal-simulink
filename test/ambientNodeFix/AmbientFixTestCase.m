classdef (Abstract) AmbientFixTestCase < matlab.unittest.TestCase
    % AMBIENTFIXTESTCASE Base class for the ambient-node fix verification
    % tests. It writes a log file next to the test class file.
    %
    % Each run overwrites <TestClassName>.log in the folder of the test
    % class. The log contains:
    %   - a header (date, MATLAB release, host, project folder)
    %   - one section per test, with the details that the test writes
    %     using logLine, followed by PASS, FAIL, or INCOMPLETE and the
    %     failure diagnostics
    %   - a summary
    %
    % Each test method must start with
    %   test.beginTest("descriptive name");
    % so that the log has a readable heading for the test.

    % Copyright 2026 The MathWorks, Inc.

    properties (SetAccess = private)
        TestLog % AmbientFixLog shared by all tests in the class
        ProjectRoot (1,1) string = ""
    end

    properties (Access = private)
        CurrentTestName (1,1) string = ""
        CurrentStatus (1,1) string = "PASS"
        CurrentDetails (:,1) string = strings(0,1)
        CurrentStart
        FailureListeners
    end

    properties (Constant, Access = private)
        FailureEvents = ["VerificationFailed", "AssertionFailed", ...
            "FatalAssertionFailed", "AssumptionFailed", "ExceptionThrown"]
    end

    methods (Abstract, Static)
        title = logTitle()
    end

    methods (TestClassSetup)
        function openTestLog(test)
            className = string(class(test));
            folder = string(fileparts(which(className)));
            test.TestLog = AmbientFixLog(fullfile(folder, className + ".log"), ...
                className, test.logTitle());
            log = test.TestLog;
            test.addTeardown(@() log.close());

            % Failures outside a test method (class setup or teardown)
            % would otherwise not reach the log
            classListeners = event.listener.empty;
            for e = AmbientFixTestCase.FailureEvents
                classListeners(end+1) = addlistener(test, e, ...
                    @(~, eventData) logClassLevelEvent(log, e, eventData)); %#ok<AGROW>
            end
            test.addTeardown(@() delete(classListeners));

            prj = matlab.project.rootProject;
            if isempty(prj)
                log.line("ERROR: the ImportMotorCADThermalModel project is not open.");
                log.line("Run openProject(""ImportMotorCADThermalModel.prj"") first.");
            end
            test.assertNotEmpty(prj, ...
                'Open the ImportMotorCADThermalModel project before running these tests.');
            test.ProjectRoot = string(prj.RootFolder);
        end
    end

    methods (TestMethodSetup)
        function startRecording(test)
            test.CurrentTestName = "";
            test.CurrentStatus = "PASS";
            test.CurrentDetails = strings(0,1);
            test.CurrentStart = tic;

            test.TestLog.InTestMethod = true;
            listeners = event.listener.empty;
            for e = AmbientFixTestCase.FailureEvents
                listeners(end+1) = addlistener(test, e, ...
                    @(~, eventData) test.noteFailure(e, eventData)); %#ok<AGROW>
            end
            test.FailureListeners = listeners;

            % Added first, so it runs after any teardown the test adds
            test.addTeardown(@() test.finishRecording());
        end
    end

    methods (Access = protected)
        function beginTest(test, name)
            % BEGINTEST Name the current test and start its log section.
            test.CurrentTestName = string(name);
            test.TestLog.section(test.CurrentTestName);
        end

        function logLine(test, fmt, varargin)
            % LOGLINE Write a detail line to the log (sprintf syntax).
            test.TestLog.line(fmt, varargin{:});
        end

        function p = projectFile(test, relativePath)
            % PROJECTFILE Full path of a file given relative to the
            % project root, for example "data/e5_IM_HWJ.mot".
            p = fullfile(test.ProjectRoot, relativePath);
        end

        function results = runNestedSuite(test, relativePath)
            % RUNNESTEDSUITE Run an existing test file in a separate test
            % runner, write each of its results to the log, and verify
            % that they all passed.
            import matlab.unittest.TestRunner
            import matlab.unittest.TestSuite
            import matlab.unittest.plugins.DiagnosticsRecordingPlugin

            fullPath = test.projectFile(relativePath);
            test.logLine("Suite file : %s", relativePath);
            test.assertTrue(isfile(fullPath), "Test file not found: " + fullPath);

            suite = TestSuite.fromFile(fullPath);
            test.logLine("Tests      : %d", numel(suite));
            test.assertNotEmpty(suite, "No tests found in " + relativePath);

            runner = TestRunner.withNoPlugins;
            runner.addPlugin(DiagnosticsRecordingPlugin);
            results = runner.run(suite);

            for r = results
                if r.Passed
                    status = "PASS";
                elseif r.Failed
                    status = "FAIL";
                else
                    status = "INCOMPLETE";
                end
                test.logLine("[%s] %s  (%.1f s)", status, r.Name, r.Duration);
                if ~r.Passed
                    records = r.Details.DiagnosticRecord;
                    for iRec = 1:numel(records)
                        report = strjoin(string(records(iRec).Report), newline);
                        if strlength(report) > 3000
                            report = extractBefore(report, 3001) + " ...(truncated)";
                        end
                        test.logLine("      %s", strrep(report, newline, newline + "      "));
                    end
                end
            end
            test.logLine("Totals     : %d passed, %d failed, %d incomplete", ...
                nnz([results.Passed]), nnz([results.Failed]), nnz([results.Incomplete]));

            failedNames = string({results(~[results.Passed]).Name});
            test.verifyEmpty(failedNames, ...
                "These tests in " + relativePath + " did not pass: " + strjoin(failedNames, ", "));
        end
    end

    methods (Access = private)
        function noteFailure(test, eventName, eventData)
            if eventName == "AssumptionFailed"
                if test.CurrentStatus == "PASS"
                    test.CurrentStatus = "INCOMPLETE";
                end
            else
                test.CurrentStatus = "FAIL";
            end
            test.CurrentDetails(end+1) = eventName + ": " + describeEvent(eventData);
        end

        function finishRecording(test)
            delete(test.FailureListeners);
            test.FailureListeners = [];
            test.TestLog.InTestMethod = false;
            name = test.CurrentTestName;
            if name == ""
                name = "(test did not call beginTest)";
                test.TestLog.section(name);
            end
            test.TestLog.recordResult(name, test.CurrentStatus, ...
                toc(test.CurrentStart), test.CurrentDetails);
        end
    end
end

function logClassLevelEvent(log, eventName, eventData)
    % Log a failure that happens outside a test method
    if log.InTestMethod || log.IsClosed
        return
    end
    log.line("CLASS-LEVEL %s (every test in this class is affected): %s", ...
        eventName, describeEvent(eventData));
end

function text = describeEvent(eventData)
    % Short, readable text for a qualification or exception event
    maxLen = 2000;
    text = "";
    try
        if isa(eventData, 'matlab.unittest.qualifications.ExceptionEventData')
            ex = eventData.Exception;
            text = string(ex.identifier) + " " + string(ex.message);
            if ~isempty(ex.stack)
                text = text + newline + sprintf("at %s (line %d)", ex.stack(1).name, ex.stack(1).line);
            end
        else
            parts = strings(0,1);
            for diagResults = {eventData.TestDiagnosticResults, eventData.FrameworkDiagnosticResults}
                for k = 1:numel(diagResults{1})
                    parts(end+1) = strjoin(string(diagResults{1}(k).DiagnosticText), newline); %#ok<AGROW>
                end
            end
            text = strjoin(parts(parts ~= ""), newline);
        end
    catch
        % Diagnostics are not essential; fall back to the event class
    end
    if text == ""
        text = "(no diagnostic text) " + string(class(eventData));
    end
    if strlength(text) > maxLen
        text = extractBefore(text, maxLen + 1) + " ...(truncated)";
    end
end
