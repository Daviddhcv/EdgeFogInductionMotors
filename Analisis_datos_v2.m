%% =========================================================================
%  ANALISIS METROLOGICO DISTRIBUIDO EDGE-FOG EN MOTORES DE INDUCCION (v2)
%  Heterogeneous Multiprotocol IIoT Testbed Validation (300 Ensayos)
%  Universidad Politecnica Salesiana - Grupo GISTEL / SMART-TECH
%  Autor: David H. Cardenas-Villacres et al.
% =========================================================================
clear; clc; close all;

%% 1. CONFIGURACION DE ENTORNO Y CARGA DE DATOS
nombreArchivo = 'Dataset_Completo_300_Muestras_Motor_Edge_Fog.xlsx';
hojaDatos     = 'Raw_300_Trials';

fprintf('========================================================================\n');
fprintf('  INICIANDO PROCESAMIENTO DEL DATASET (v2): %s\n', nombreArchivo);
fprintf('========================================================================\n');

if ~isfile(nombreArchivo)
    error('El archivo "%s" no existe en la ruta actual de MATLAB.', nombreArchivo);
end

% Se leen los datos preservando los nombres originales de las columnas
opts = detectImportOptions(nombreArchivo, 'Sheet', hojaDatos);
opts.VariableNamingRule = 'preserve';
T = readtable(nombreArchivo, opts);

fprintf('-> Dimension de la matriz de datos: %d filas x %d columnas.\n', height(T), width(T));

%% 2. FUNCION DE CONVERSION SEGURA (SIN RESCATE DE FECHAS)
% Convierte celdas de texto o numericas a vector double homogeneo.
% Si aparece una celda corrupta (datetime/NaN), se marca como NaN para
% no alterar silenciosamente las medias ni desviaciones estandar.
to_num = @(col) convertir_a_double_estricto(col);

%% 3. EXTRACCION Y NORMALIZACION METROLOGICA PASO A PASO
% A. Deslizamiento estimado (s): si viene escalado por 10^4 (ej: 132 -> 0.0132)
slip_norm = to_num(T.Estimated_Slip_s);
idx_slip = (slip_norm > 1.0);
slip_norm(idx_slip) = slip_norm(idx_slip) / 10000;

% B. Corriente RMS y Amplitud Fundamental A1 (A): corregir enteros escalados x1000
I_rms_norm = to_num(T.I_RMS_A);
idx_irms = (I_rms_norm > 100);
I_rms_norm(idx_irms) = I_rms_norm(idx_irms) / 1000;

A1_norm = to_num(T.Fundamental_A1_Peak_A);
idx_A1 = (A1_norm > 100);
A1_norm(idx_A1) = A1_norm(idx_A1) / 1000;

% C. Frecuencia fundamental (Hz): si viene escalada por 1000 (ej: 60002 -> 60.002 Hz)
f1_norm = to_num(T.Fundamental_Freq_Hz);
idx_f1 = (f1_norm > 1000);
f1_norm(idx_f1) = f1_norm(idx_f1) / 1000;

% D. Componentes Espectrales en dB (Ab, A5, Aecc)
Ab_norm   = to_num(T.Sideband_Ab_dB);
A5_norm   = to_num(T.Harmonic_A5_dB);
Aecc_norm = to_num(T.Eccentricity_Aecc_dB);

% E. THD_i y TDD (%)
THDi_norm = to_num(T.THD_i_Percent);
TDD_norm  = to_num(T.TDD_Percent);

% F. Metricas de Red y Latencia Post-Ventana t_E2E (ms)
lat_e2e   = to_num(T.End_to_End_Latency_ms);

% G. Errores Metrologicos frente a Clase A (calculados directamente de la hoja)
err_A1 = to_num(T.Error_A1_Percent);
idx_eA1 = (err_A1 > 10.0);
err_A1(idx_eA1) = err_A1(idx_eA1) / 100;

err_Ab = to_num(T.Error_Ab_Percent);
idx_eAb = (err_Ab > 10.0);
err_Ab(idx_eAb) = err_Ab(idx_eAb) / 100;

err_f = to_num(T.Freq_Deviation_Hz);
idx_ef = (err_f > 0.5);
err_f(idx_ef) = err_f(idx_ef) / 1000;

err_s = to_num(T.Slip_Discrepancy);
idx_es = (err_s > 0.1);
err_s(idx_es) = err_s(idx_es) / 10000;

% Consolidacion en tabla limpia
DataClean = table();
DataClean.Trial_ID          = to_num(T.Trial_ID);
DataClean.Block_ID          = string(T.Block_ID);
DataClean.Fault_Class       = string(T.Fault_Class);
DataClean.Torque_Load_Ratio = to_num(T.Torque_Load_Ratio);
DataClean.Slip              = slip_norm;
DataClean.I_RMS             = I_rms_norm;
DataClean.Fundamental_A1    = A1_norm;
DataClean.Fundamental_Freq  = f1_norm;
DataClean.Ab_dB             = Ab_norm;
DataClean.A5_dB             = A5_norm;
DataClean.Aecc_dB           = Aecc_norm;
DataClean.THD_i             = THDi_norm;
DataClean.TDD               = TDD_norm;
DataClean.Latency_ms        = lat_e2e;
DataClean.Error_A1_Pct      = err_A1;
DataClean.Error_Ab_Pct      = err_Ab;
DataClean.Freq_Dev_Hz       = err_f;
DataClean.Slip_Disc         = err_s;

fprintf('-> Limpieza y normalizacion completadas.\n');
fprintf('-> Celdas NaN detectadas en Raw_300_Trials: %d\n\n', ...
    sum(ismissing(DataClean(:, 4:end)), 'all'));

%% 4. VERIFICACION DE DISTRIBUCION DE CARGA (Torque_Load_Ratio)
fprintf('========================================================================\n');
fprintf('  DISTRIBUCION REAL DE ENSAYOS POR NIVEL DE TORQUE\n');
fprintf('========================================================================\n');
torques = unique(DataClean.Torque_Load_Ratio, 'sorted');
for k = 1:length(torques)
    cnt = sum(DataClean.Torque_Load_Ratio == torques(k));
    fprintf('  Torque_Load_Ratio = %.2f  ->  %d ensayos\n', torques(k), cnt);
end
fprintf('========================================================================\n\n');

%% 5. SINTESIS ESTADISTICA POR BLOQUES (B1 - B10)
fprintf('========================================================================================\n');
fprintf('  SINTESIS ESTADISTICA DE INDICADORES FISICOS (10 BLOQUES x 30 ENSAYOS)\n');
fprintf('========================================================================================\n');
fprintf('%-6s | %-12s | %-17s | %-12s | %-12s | %-12s | %-13s\n', ...
    'Bloque', 'Clase / Carga', 's [-]', 'Ab [dB]', 'A5 [dB]', 'Aecc [dB]', 'THDi [%]');
fprintf('----------------------------------------------------------------------------------------\n');

bloquesUnicos = unique(DataClean.Block_ID, 'stable');
for b = 1:length(bloquesUnicos)
    bID = bloquesUnicos(b);
    idx = (DataClean.Block_ID == bID);
    
    claseMotor  = DataClean.Fault_Class(find(idx, 1));
    torqueCarga = DataClean.Torque_Load_Ratio(find(idx, 1));
    condicionStr = sprintf('%s / %.2f', claseMotor, torqueCarga);
    
    fprintf('%-6s | %-12s | %0.4f +/- %0.4f | %5.1f +/- %0.1f | %5.1f +/- %0.1f | %5.1f +/- %0.1f | %0.2f +/- %0.2f\n', ...
        bID, condicionStr, ...
        mean(DataClean.Slip(idx), 'omitnan'),   std(DataClean.Slip(idx), 'omitnan'), ...
        mean(DataClean.Ab_dB(idx), 'omitnan'),  std(DataClean.Ab_dB(idx), 'omitnan'), ...
        mean(DataClean.A5_dB(idx), 'omitnan'),  std(DataClean.A5_dB(idx), 'omitnan'), ...
        mean(DataClean.Aecc_dB(idx), 'omitnan'),std(DataClean.Aecc_dB(idx), 'omitnan'), ...
        mean(DataClean.THD_i(idx), 'omitnan'),  std(DataClean.THD_i(idx), 'omitnan'));
end
fprintf('========================================================================================\n\n');

%% 6. METRICAS DE ERROR METROLOGICO (SIN VALORES HARD-CODED)
fprintf('========================================================================================\n');
fprintf('  COMPARATIVA METROLOGICA EDGE-FOG IpDFT VS. CLASE A (DESDE ARCHIVO)\n');
fprintf('========================================================================================\n');
fprintf('%-38s | %-10s | %-10s | %-12s\n', ...
    'Magnitud Evaluada', 'Max Error', 'Mean Error', 'Std. Dev.');
fprintf('----------------------------------------------------------------------------------------\n');

fprintf('%-38s | %6.2f%%    | %6.2f%%    | +/- %5.2f%%\n', ...
    'Amplitud Fundamental (Error_A1)', ...
    max(DataClean.Error_A1_Pct, [], 'omitnan'), ...
    mean(DataClean.Error_A1_Pct, 'omitnan'), ...
    std(DataClean.Error_A1_Pct, 'omitnan'));

fprintf('%-38s | %6.2f%%    | %6.2f%%    | +/- %5.2f%%\n', ...
    'Banda Lateral Rotura Barras (Error_Ab)', ...
    max(DataClean.Error_Ab_Pct, [], 'omitnan'), ...
    mean(DataClean.Error_Ab_Pct, 'omitnan'), ...
    std(DataClean.Error_Ab_Pct, 'omitnan'));

fprintf('%-38s | %6.3f Hz  | %6.3f Hz  | +/- %5.3f Hz\n', ...
    'Pico de Frecuencia (Delta_f)', ...
    max(DataClean.Freq_Dev_Hz, [], 'omitnan'), ...
    mean(DataClean.Freq_Dev_Hz, 'omitnan'), ...
    std(DataClean.Freq_Dev_Hz, 'omitnan'));

fprintf('%-38s | %6.4f     | %6.4f     | +/- %6.4f\n', ...
    'Deslizamiento Rotorico (Delta_s)', ...
    max(DataClean.Slip_Disc, [], 'omitnan'), ...
    mean(DataClean.Slip_Disc, 'omitnan'), ...
    std(DataClean.Slip_Disc, 'omitnan'));
fprintf('========================================================================================\n\n');

%% 7. METRICAS DE RED IIoT ACTUALIZADAS (T_hop = 1.024 s, 692 B / 264 B)
fprintf('========================================================================================\n');
fprintf('  RENDIMIENTO DE RED IIoT Y TELEMETRIA (SUBMISSION 3: T_hop = 1.024 s)\n');
fprintf('========================================================================================\n');

T_hop = 1.024; % Intervalo de salto con 50% de solapamiento (s)

% Trifasico: 692 bytes por salto vs 480 kbps crudo
payload_3ph = 692;
rate_raw_3ph  = 480.00; % kbps
rate_part_3ph = (payload_3ph * 8) / T_hop / 1000; % kbps
red_3ph       = (1 - rate_part_3ph / rate_raw_3ph) * 100;

% Monofasico: 264 bytes por salto vs 160 kbps crudo
payload_1ph = 264;
rate_raw_1ph  = 160.00; % kbps
rate_part_1ph = (payload_1ph * 8) / T_hop / 1000; % kbps
red_1ph       = (1 - rate_part_1ph / rate_raw_1ph) * 100;

lat_mean   = mean(DataClean.Latency_ms, 'omitnan');
lat_median = median(DataClean.Latency_ms, 'omitnan');
lat_p99    = prctile(DataClean.Latency_ms, 99);
lat_jitter = std(DataClean.Latency_ms, 'omitnan');

fprintf('  * 3-Phase Raw vs. Edge-Fog:         %.2f kbps -> %.3f kbps (Reduccion: %.2f%%)\n', ...
    rate_raw_3ph, rate_part_3ph, red_3ph);
fprintf('  * 1-Phase Raw vs. Edge-Fog:         %.2f kbps -> %.3f kbps (Reduccion: %.2f%%)\n', ...
    rate_raw_1ph, rate_part_1ph, red_1ph);
fprintf('  * Latencia Post-Ventana Media:      %.2f ms\n', lat_mean);
fprintf('  * Latencia Post-Ventana Mediana:    %.2f ms\n', lat_median);
fprintf('  * Latencia Percentil 99:            %.2f ms (Limite < 100 ms)\n', lat_p99);
fprintf('  * Jitter de Transmision:            +/- %.2f ms\n', lat_jitter);
fprintf('========================================================================================\n\n');

%% 8. EXPORTAR RESUMEN LIMPIO A CSV (REPRODUCIBLE EN ZENODO v2)
writetable(DataClean, 'Raw_300_Trials_Clean_v2.csv');
fprintf('-> Archivo limpio exportado: Raw_300_Trials_Clean_v2.csv\n');

%% =========================================================================
%  FUNCION AUXILIAR LOCAL
% =========================================================================
function out = convertir_a_double_estricto(col)
    % Convierte celdas numericas o de texto a double.
    % No intenta interpretar fechas (datetime) como numeros para evitar errores.
    n = height(col);
    if n == 0
        n = length(col);
    end
    out = NaN(n, 1);
    
    if iscell(col)
        for i = 1:n
            elem = col{i};
            if isnumeric(elem)
                out(i) = double(elem);
            elseif ischar(elem) || isstring(elem)
                s = regexprep(string(elem), ',', '.');
                out(i) = str2double(s);
            else
                out(i) = NaN;
            end
        end
    elseif isstring(col) || ischar(col)
        s = regexprep(string(col), ',', '.');
        out = str2double(s);
    elseif isdatetime(col)
        out(:) = NaN;
    else
        out = double(col);
    end
end