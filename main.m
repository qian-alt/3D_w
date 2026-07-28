clc; clear;

%% 参数设置
L = 128;
Delta_num = 10;
T = 3000; S = 4;
md = 256;
len_skm = 128;
num_vertex_w = 640;
experiment_seed = 1;
rng(experiment_seed, 'twister');

% 三层噪声参数（σ1 < σ2 < σ3）
sigma_E_master = 1.5;      % 最内层：Transparent 仅保留轻微表面扰动
sigma_E_trans  = 10;     % 中层：Sufficient 仅保留粗略轮廓
sigma_E_suff   = 100;    % 最外层，最大噪声

%% 加载STL文件
model_file = 'Robot.stl';
F = stlread(model_file);
Points = F.Points;
ConnectivityList = F.ConnectivityList;

%% PCA + 方向校正
[num, ~] = size(Points);
Points_cen = sum(Points) / num;
Points_amend = Points - Points_cen;% 去中心化后的坐标，去除平移
Points_x = Points_amend(:,1);
Points_y = Points_amend(:,2);
Points_z = Points_amend(:,3);
C = [sum(Points_x.*Points_x), sum(Points_x.*Points_y), sum(Points_x.*Points_z); ...   % C = Points_amend' * Points_amend;
     sum(Points_x.*Points_y), sum(Points_y.*Points_y), sum(Points_y.*Points_z); ...
     sum(Points_x.*Points_z), sum(Points_y.*Points_z), sum(Points_z.*Points_z)];
[e_vector, ~] = eig(C);% PCA 相当于自动找到模型自身的长度，宽度，厚度方向，每个顶点原来使用世界坐标系的 x,y,z，现在改为使用模型自身的三个主轴。模型旋转，PCA主轴也会旋转
Points_amend_new = [Points_amend*e_vector(:,1), ...
    Points_amend*e_vector(:,2), Points_amend*e_vector(:,3)];% PCA对齐后的坐标，对角线元素为模型在x,y,z方向上的离散程度，其余元素表示两个坐标之间的关联程度
direction_signs = ones(1, 3);
for axis_index = 1:3
    axis_values = Points_amend_new(:, axis_index);
    if nnz(axis_values > mean(axis_values)) > ...
            nnz(axis_values <= mean(axis_values))
        direction_signs(axis_index) = -1;
    end
end
[Points_amend_new(:,1), Points_amend_new(:,2), Points_amend_new(:,3)] = ...
    Dire_corr(Points_amend_new(:,1), Points_amend_new(:,2), Points_amend_new(:,3));
xyz_min = min(Points_amend_new);
xyz_max = max(Points_amend_new);
display_shift = -xyz_min + xyz_max;
Points_amend_new = Points_amend_new + display_shift;% 将模型移动到正坐标区域

%% 球坐标转换
Points_x_new = Points_amend_new(:,1);
Points_y_new = Points_amend_new(:,2);
Points_z_new = Points_amend_new(:,3);
r = sqrt(Points_x_new.*Points_x_new + Points_y_new.*Points_y_new + Points_z_new.*Points_z_new);
theta = acos(Points_z_new ./ r);
pha = atan(Points_y_new ./ Points_x_new);

%% 归一化半径为1000，抵御缩放，
radius_scale = mean(r) / 1000;
r = r / radius_scale;
display_transform.pca_vectors = e_vector;
display_transform.direction_signs = direction_signs;
display_transform.shift = display_shift;
display_transform.radius_scale = radius_scale;

%% 生成共享参数（三层共用）
% G矩阵和index_G LUT条目使用了哪些指纹比特
G_zero = 1;
index_G = zeros(T, 1);
while isempty(G_zero) == 0
    G = zeros(T, L);
    for i = 1:T
        j = randi([1, L]);
        G(i, j) = 1;
        index_G(i) = j;
    end
    sum_G = sum(G);
    G_zero = find(sum_G < S);
end

% SD_w, A, index_sd（三层共用） 生成所有投影方向和秘密投影方向，index_sd：记录 A 中每个方向在 SD_w 中的位置。
[SD_w, A, index_sd] = SD_gen(num_vertex_w, md, len_skm);

% Delta和delta
Delta = 10 / Delta_num;
length_vertex = length(theta);
repeat_t = floor(length_vertex / num_vertex_w);
key_skm_shared = randi([1, 1000000], repeat_t + 3, 1);
% 1 : repeat_t 每个完整顶点块的 SKm 生成种子
% repeat_t + 1 剩余顶点块的 SKm 生成种子
% repeat_t + 2 顶点随机排列 index_th 的种子
% repeat_t + 3 抖动向量 delta 的种子
rng(key_skm_shared(repeat_t + 3));
delta = Delta * rand(len_skm, repeat_t) - Delta/2;

fprintf('预处理和共享参数生成完成。\n');
fprintf('顶点数: %d, repeat_t: %d\n', length_vertex, repeat_t);

%% 生成三层独立 ELUT
% ELUT 独立（不同 σ），但 key_skm 共用，保证 SKm 一致
% 这样复合 DLUT 用单一 SKm 索引才能正确抵消所有层
ELUT_master = ELUT_Gen(sigma_E_master, T);
ELUT_trans  = ELUT_Gen(sigma_E_trans, T);
ELUT_suff   = ELUT_Gen(sigma_E_suff, T);

% 三层共用同一个 key_skm → 每 block 的 SKm 相同
key_skm_all = randi([1, 1000000], repeat_t + 3, 1);

fprintf('三层独立参数生成完成（共用 key_skm）。\n');

%% ===== 加密：一次循环，ELUT_all = E_m + E_t + E_s =====
% 因为 SKm 共用，直接 ELUT_all 用同一个 SKm 索引，等价于分别索引后相加
ELUT_all = ELUT_master + ELUT_trans + ELUT_suff;

rng(key_skm_shared(repeat_t + 2));
index_th = randperm(length_vertex);

r_e = r;
for k = 0:num_vertex_w:(repeat_t-1)*num_vertex_w % 初始值：步长：最终值
    idx = index_th(k+1:k+num_vertex_w);% 获得当前顶点块的所有编号
    r_i = r_e(idx);% 取出当前顶点块的顶点
    % QIM 水印基准
    r_vec = water_embed_c(r_i, A, Delta, delta(:, k/num_vertex_w + 1));
    SKm = SKm_Gen(index_G, md, len_skm, S, T, L, key_skm_all(k/num_vertex_w + 1));% 为当前块生成skm
    for i = 1:md
        pad_i = 0;
        for j = 1:S
            pad_i = pad_i + ELUT_all(SKm((i-1)*S + j));
        end
        r_i = r_i + pad_i * SD_w(:, i);
    end
    r_e(idx) = r_i + r_vec;
end
% 剩余顶点
idx = index_th(k+num_vertex_w+1:length_vertex);
r_i = r_e(idx);
SKm = SKm_Gen(index_G, md, len_skm, S, T, L, key_skm_all(k/num_vertex_w + 2));
for i = 1:md
    pad_i = 0;
    for j = 1:S
        pad_i = pad_i + ELUT_all(SKm((i-1)*S + j));
    end
    r_i = r_i + pad_i * SD_w(1:length(r_i), i);%剩余块顶点数少，取前1:length(r_i)个方向
end
r_e(idx) = r_i;
r_encrypted = r_e;
fprintf('加密完成（单次循环，ELUT_all）。\n');

%% 将加密结果转为3D坐标
x_e = r_encrypted .* sin(theta) .* cos(pha);
y_e = r_encrypted .* sin(theta) .* sin(pha);
z_e = r_encrypted .* cos(theta);
Points_encrypted = [x_e, y_e, z_e];

%% 生成用户专属水印
rng(1);
w_master = sign(randi([0, 1], L, 1) - 1/2);
rng(2);
w_trans  = sign(randi([0, 1], L, 1) - 1/2);
rng(3);
w_suff   = sign(randi([0, 1], L, 1) - 1/2);

W_master = Delta/(4*S) * G * w_master;
W_trans  = Delta/(4*S) * G * w_trans;
W_suff   = Delta/(4*S) * G * w_suff;

%% ===== 构造三级复合 DLUT =====
% D_suff   = -(E_suff) + W_k
D_suff = -ELUT_suff + W_suff;

% D_trans  = -(E_suff + E_trans) + W_k
D_trans = -(ELUT_suff + ELUT_trans) + W_trans;

% D_master = -(E_suff + E_trans + E_master) + W_k
D_master = -(ELUT_suff + ELUT_trans + ELUT_master) + W_master;

fprintf('三个用户的复合DLUT生成完成。\n');

%% ===== 解密：每个用户一次循环 =====
% key_skm 共用，复合 DLUT 用同一个 SKm 索引即可正确抵消
rng(key_skm_shared(repeat_t + 2));
index_th_dec = randperm(length_vertex);

r_ee = sqrt(x_e.*x_e + y_e.*y_e + z_e.*z_e);

% --- K_suff 用户 ---
r_d = r_ee;
for k = 0:num_vertex_w:(repeat_t-1)*num_vertex_w
    idx = index_th_dec(k+1:k+num_vertex_w);
    r_i = r_d(idx);
    SKm = SKm_Gen(index_G, md, len_skm, S, T, L, key_skm_all(k/num_vertex_w + 1));
    for i = 1:md
        pad_val = 0;
        for j = 1:S
            pad_val = pad_val + D_suff(SKm((i-1)*S + j));
        end
        r_i = r_i + pad_val * SD_w(:, i);
    end
    r_d(idx) = r_i;
end
idx = index_th_dec(k+num_vertex_w+1:length_vertex);
r_i = r_d(idx);
SKm = SKm_Gen(index_G, md, len_skm, S, T, L, key_skm_all(k/num_vertex_w + 2));
for i = 1:md
    pad_val = 0;
    for j = 1:S
        pad_val = pad_val + D_suff(SKm((i-1)*S + j));
    end
    r_i = r_i + pad_val * SD_w(1:length(r_i), i);
end
r_d(idx) = r_i;
r_d_suff = r_d;
fprintf('K_suff   用户解密完成。\n');

% --- K_trans 用户 ---
r_d = r_ee;
for k = 0:num_vertex_w:(repeat_t-1)*num_vertex_w
    idx = index_th_dec(k+1:k+num_vertex_w);
    r_i = r_d(idx);
    SKm = SKm_Gen(index_G, md, len_skm, S, T, L, key_skm_all(k/num_vertex_w + 1));
    for i = 1:md
        pad_val = 0;
        for j = 1:S
            pad_val = pad_val + D_trans(SKm((i-1)*S + j));
        end
        r_i = r_i + pad_val * SD_w(:, i);
    end
    r_d(idx) = r_i;
end
idx = index_th_dec(k+num_vertex_w+1:length_vertex);
r_i = r_d(idx);
SKm = SKm_Gen(index_G, md, len_skm, S, T, L, key_skm_all(k/num_vertex_w + 2));
for i = 1:md
    pad_val = 0;
    for j = 1:S
        pad_val = pad_val + D_trans(SKm((i-1)*S + j));
    end
    r_i = r_i + pad_val * SD_w(1:length(r_i), i);
end
r_d(idx) = r_i;
r_d_trans = r_d;
fprintf('K_trans  用户解密完成。\n');

% --- K_master 用户 ---
r_d = r_ee;
for k = 0:num_vertex_w:(repeat_t-1)*num_vertex_w
    idx = index_th_dec(k+1:k+num_vertex_w);
    r_i = r_d(idx);
    SKm = SKm_Gen(index_G, md, len_skm, S, T, L, key_skm_all(k/num_vertex_w + 1));
    for i = 1:md
        pad_val = 0;
        for j = 1:S
            pad_val = pad_val + D_master(SKm((i-1)*S + j));
        end
        r_i = r_i + pad_val * SD_w(:, i);
    end
    r_d(idx) = r_i;
end
idx = index_th_dec(k+num_vertex_w+1:length_vertex);
r_i = r_d(idx);
SKm = SKm_Gen(index_G, md, len_skm, S, T, L, key_skm_all(k/num_vertex_w + 2));
for i = 1:md
    pad_val = 0;
    for j = 1:S
        pad_val = pad_val + D_master(SKm((i-1)*S + j));
    end
    r_i = r_i + pad_val * SD_w(1:length(r_i), i);
end
r_d(idx) = r_i;
r_d_master = r_d;
fprintf('K_master 用户解密完成。\n');

%% 球坐标转直角坐标
theta_e = acos(z_e ./ r_ee);
pha_e = atan(y_e ./ x_e);

x_d_master = r_d_master .* sin(theta_e) .* cos(pha_e);
y_d_master = r_d_master .* sin(theta_e) .* sin(pha_e);
z_d_master = r_d_master .* cos(theta_e);
Points_master = [x_d_master, y_d_master, z_d_master];

x_d_trans = r_d_trans .* sin(theta_e) .* cos(pha_e);
y_d_trans = r_d_trans .* sin(theta_e) .* sin(pha_e);
z_d_trans = r_d_trans .* cos(theta_e);
Points_trans = [x_d_trans, y_d_trans, z_d_trans];

x_d_suff = r_d_suff .* sin(theta_e) .* cos(pha_e);
y_d_suff = r_d_suff .* sin(theta_e) .* sin(pha_e);
z_d_suff = r_d_suff .* cos(theta_e);
Points_suff = [x_d_suff, y_d_suff, z_d_suff];

% 原始对象（标准化后）
x_r = r .* sin(theta) .* cos(pha);
y_r = r .* sin(theta) .* sin(pha);
z_r = r .* cos(theta);
Points_original = [x_r, y_r, z_r];

fprintf('所有解密的3D坐标转换完成。\n');

%% 服务端水印检测
% 三层共用 key_skm_all → SKm 一致 → detection 用同一个检测密钥
key_skm_detect = key_skm_all;
key_skm_detect(repeat_t+2) = key_skm_shared(repeat_t+2);
key_skm_detect(repeat_t+3) = key_skm_shared(repeat_t+3);

% --- K_master: D_master = -E_all + W, 不残留噪声 ---
[w_aa_m, w_a_m] = detection_new(Points_master, Delta_num, key_skm_detect, A, index_G, ...
    G, md, len_skm, S, T, index_sd, L, ConnectivityList, num_vertex_w);
ber_master = length(find(w_master ~= w_a_m)) / L;

% --- K_trans: 残留 E_master ---
r_clean = r_d_trans;
for k = 0:num_vertex_w:(repeat_t-1)*num_vertex_w
    idx = index_th_dec(k+1:k+num_vertex_w);
    r_i = r_clean(idx);
    SKm = SKm_Gen(index_G, md, len_skm, S, T, L, key_skm_all(k/num_vertex_w + 1));
    for i = 1:md
        pad_val = 0;
        for j = 1:S
            pad_val = pad_val - ELUT_master(SKm((i-1)*S + j));
        end
        r_i = r_i + pad_val * SD_w(:, i);
    end
    r_clean(idx) = r_i;
end
idx = index_th_dec(k+num_vertex_w+1:length_vertex);
r_i = r_clean(idx);
SKm = SKm_Gen(index_G, md, len_skm, S, T, L, key_skm_all(k/num_vertex_w + 2));
for i = 1:md
    pad_val = 0;
    for j = 1:S
        pad_val = pad_val - ELUT_master(SKm((i-1)*S + j));
    end
    r_i = r_i + pad_val * SD_w(1:length(r_i), i);
end
r_clean(idx) = r_i;
xc = r_clean .* sin(theta_e) .* cos(pha_e);
yc = r_clean .* sin(theta_e) .* sin(pha_e);
zc = r_clean .* cos(theta_e);
[w_aa_t, w_a_t] = detection_new([xc, yc, zc], Delta_num, key_skm_detect, A, index_G, ...
    G, md, len_skm, S, T, index_sd, L, ConnectivityList, num_vertex_w);
ber_trans = length(find(w_trans ~= w_a_t)) / L;

% --- K_saaS: 残留 E_master + E_trans ---
r_clean = r_d_suff;
for k = 0:num_vertex_w:(repeat_t-1)*num_vertex_w
    idx = index_th_dec(k+1:k+num_vertex_w);
    r_i = r_clean(idx);
    SKm = SKm_Gen(index_G, md, len_skm, S, T, L, key_skm_all(k/num_vertex_w + 1));
    for i = 1:md
        pad_val = 0;
        for j = 1:S
            pad_val = pad_val - ELUT_master(SKm((i-1)*S + j)) - ELUT_trans(SKm((i-1)*S + j));
        end
        r_i = r_i + pad_val * SD_w(:, i);
    end
    r_clean(idx) = r_i;
end
idx = index_th_dec(k+num_vertex_w+1:length_vertex);
r_i = r_clean(idx);
SKm = SKm_Gen(index_G, md, len_skm, S, T, L, key_skm_all(k/num_vertex_w + 2));
for i = 1:md
    pad_val = 0;
    for j = 1:S
        pad_val = pad_val - ELUT_master(SKm((i-1)*S + j)) - ELUT_trans(SKm((i-1)*S + j));
    end
    r_i = r_i + pad_val * SD_w(1:length(r_i), i);
end
r_clean(idx) = r_i;
xc = r_clean .* sin(theta_e) .* cos(pha_e);
yc = r_clean .* sin(theta_e) .* sin(pha_e);
zc = r_clean .* cos(theta_e);
[w_aa_s, w_a_s] = detection_new([xc, yc, zc], Delta_num, key_skm_detect, A, index_G, ...
    G, md, len_skm, S, T, index_sd, L, ConnectivityList, num_vertex_w);
ber_suff = length(find(w_suff ~= w_a_s)) / L;

%% 输出检测结果
fprintf('\n========== 水印检测结果 ==========\n');
fprintf('K_master 用户: BER = %.4f (%d/%d)\n', ber_master, ...
    length(find(w_master ~= w_a_m)), L);
fprintf('K_trans  用户: BER = %.4f (%d/%d)\n', ber_trans, ...
    length(find(w_trans ~= w_a_t)), L);
fprintf('K_suff   用户: BER = %.4f (%d/%d)\n', ber_suff, ...
    length(find(w_suff ~= w_a_s)), L);

%% 质量评估
% 使用独立函数 quality_metrics 计算（手工数学公式）
q_encrypted = quality_metrics(r, r_encrypted);
q_suff      = quality_metrics(r, r_d_suff);
q_trans     = quality_metrics(r, r_d_trans);
q_master    = quality_metrics(r, r_d_master);

fprintf('\n========== 解密质量 (SNR dB) ==========\n');
fprintf('加密对象: SNR = %s dB, PSNR = %s dB\n', fmt(q_encrypted.SNR), fmt(q_encrypted.PSNR));
fprintf('K_suff   : SNR = %s dB, PSNR = %s dB\n', fmt(q_suff.SNR),    fmt(q_suff.PSNR));
fprintf('K_trans  : SNR = %s dB, PSNR = %s dB\n', fmt(q_trans.SNR),   fmt(q_trans.PSNR));
fprintf('K_master : SNR = %s dB, PSNR = %s dB\n', fmt(q_master.SNR),  fmt(q_master.PSNR));

%% CSV结果保存
[~, model_short, ~] = fileparts(model_file);
seed_used = experiment_seed;

p.sigma_master = sigma_E_master;
p.sigma_trans  = sigma_E_trans;
p.sigma_suff   = sigma_E_suff;
p.Delta_num    = Delta_num;
p.Delta        = Delta;
p.T            = T;
p.S            = S;
p.n            = num_vertex_w;

save_metrics(model_short, length_vertex, seed_used, p, ...
    ber_master, ber_trans, ber_suff, ...
    q_encrypted, q_suff, q_trans, q_master);

%% helper
function s = fmt(val)
    if isinf(val), s = 'Inf'; else, s = sprintf('%.2f', val); end
end
