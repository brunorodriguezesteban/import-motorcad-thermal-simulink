classdef AmbientFixLog < handle
    % AMBIENTFIXLOG Plain-text log file for the ambient-node fix
    % verification tests.
    %
    % The constructor overwrites the log file, so each run starts with a
    % fresh log. Every write then appends to the file and closes it again,
    % so the log is complete up to the last line even if MATLAB or
    % Motor-CAD stops responding during a long run.
    %
    % Example:
    %   log = AmbientFixLog("C:\tmp\tMyTest.log", "tMyTest", "My title");
    %   log.line("CapMat has %d rows", 5);
    %   log.recordResult("testOne", "PASS", 1.2, strings(0,1));
    %   log.close();

    % Copyright 2026 The MathWorks, Inc.

    properties (SetAccess = private)
        FileName (1,1) string % Full path of the log file
        NumPassed (1,1) double = 0
        NumFailed (1,1) double = 0
        NumIncomplete (1,1) double = 0
        IsClosed (1,1) logical = false
    end

    properties
        % True while a test method runs. Lets the class-level listeners in
        % AmbientFixTestCase tell class setup failures from test failures.
        InTestMethod (1,1) logical = false
    end

    properties (Constant, Access = private)
        Rule = string(repmat('-', 1, 78))
    end

    methods
        function obj = AmbientFixLog(fileName, testClassName, title)
            arguments
                fileName (1,1) string
                testClassName (1,1) string
                title (1,1) string
            end
            obj.FileName = fileName;

            % Overwrite any log from a previous run
            fid = fopen(obj.FileName, 'w');
            if fid < 0
                error('AmbientFixLog:CannotOpenLog', ...
                      'Cannot open the log file for writing: %s', obj.FileName);
            end
            fclose(fid);

            obj.write(title);
            obj.write(obj.Rule);
            obj.write("Test class : " + testClassName);
            obj.write("Log file   : " + obj.FileName);
            obj.write("Started    : " + obj.timestamp());
            obj.write("MATLAB     : " + string(version) + " (" + string(computer) + ")");
            host = string(getenv('COMPUTERNAME'));
            if host == ""
                host = string(getenv('HOSTNAME'));
            end
            obj.write("Host       : " + host);
            prj = matlab.project.rootProject;
            if isempty(prj)
                obj.write("Project    : (no project open)");
            else
                obj.write("Project    : " + string(prj.RootFolder));
            end
            obj.write(obj.Rule);
        end

        function line(obj, fmt, varargin)
            % LINE Write an indented detail line (sprintf syntax).
            text = string(sprintf(fmt, varargin{:}));
            for t = splitlines(text)'
                obj.write("    " + t);
            end
        end

        function section(obj, heading)
            % SECTION Start a new section, for example one per test.
            obj.write("");
            obj.write(">> " + string(heading));
        end

        function recordResult(obj, testName, status, durationSec, details)
            % RECORDRESULT Write the outcome of one test.
            %   status is "PASS", "FAIL", or "INCOMPLETE".
            arguments
                obj
                testName (1,1) string
                status (1,1) string {mustBeMember(status, ["PASS", "FAIL", "INCOMPLETE"])}
                durationSec (1,1) double
                details (:,1) string = strings(0,1)
            end
            switch status
                case "PASS"
                    obj.NumPassed = obj.NumPassed + 1;
                case "FAIL"
                    obj.NumFailed = obj.NumFailed + 1;
                otherwise
                    obj.NumIncomplete = obj.NumIncomplete + 1;
            end
            obj.write(sprintf("[%s] %s  (%.1f s)", status, testName, durationSec));
            for d = details'
                obj.line("%s", d);
            end
        end

        function close(obj)
            % CLOSE Write the summary. Calling CLOSE more than once has no
            % further effect.
            if obj.IsClosed
                return
            end
            obj.write("");
            obj.write(obj.Rule);
            total = obj.NumPassed + obj.NumFailed + obj.NumIncomplete;
            obj.write(sprintf("Summary    : %d tests, %d passed, %d failed, %d incomplete", ...
                total, obj.NumPassed, obj.NumFailed, obj.NumIncomplete));
            if total == 0
                obj.write("Result     : NO TESTS RAN (see messages above)");
            elseif obj.NumFailed > 0
                obj.write("Result     : FAILED");
            elseif obj.NumIncomplete > 0
                obj.write("Result     : INCOMPLETE");
            else
                obj.write("Result     : PASSED");
            end
            obj.write("Finished   : " + obj.timestamp());
            obj.IsClosed = true;
        end

        function delete(obj)
            obj.close();
        end
    end

    methods (Access = private)
        function write(obj, text)
            fid = fopen(obj.FileName, 'a');
            if fid < 0
                warning('AmbientFixLog:CannotWriteLog', ...
                        'Cannot append to the log file: %s', obj.FileName);
                return
            end
            fprintf(fid, '%s\r\n', text);
            fclose(fid);
        end
    end

    methods (Static, Access = private)
        function t = timestamp()
            t = string(datetime('now', 'Format', 'yyyy-MM-dd HH:mm:ss'));
        end
    end
end
