classdef ThermalInterfaceProbe < mcadinterface.ThermalInterface
    % THERMALINTERFACEPROBE Test-only subclass of
    % mcadinterface.ThermalInterface that reports the version of the
    % connected Motor-CAD. It is used only by tVerifyWithMotorCAD, so that
    % each log records which Motor-CAD version produced the exports.

    % Copyright 2026 The MathWorks, Inc.

    methods
        function obj = ThermalInterfaceProbe(motFile)
            obj = obj@mcadinterface.ThermalInterface(motFile);
        end

        function v = motorCADVersion(obj)
            % MOTORCADVERSION Version of the connected Motor-CAD, or
            % "unknown" if PyMotorCAD does not report it.
            v = "unknown";
            try
                v = string(char(py.str(obj.mcad.connection.program_version)));
            catch
                % Older PyMotorCAD versions do not expose program_version
            end
        end
    end
end
