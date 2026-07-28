function [w_aa, w_a] = detection_new(Points_w, Delta_num, key_skm, A, ...
        index_G, G, md, len_skm, S, T, index_sd, L, ...
        ConnectivityList, num_vertex_w) %#ok<INUSD>

[num, ~] = size(Points_w);
Points_w_cen = sum(Points_w) / num;
Points_w_amend = Points_w - Points_w_cen;
Points_w_x = Points_w_amend(:, 1);
Points_w_y = Points_w_amend(:, 2);
Points_w_z = Points_w_amend(:, 3);
C = [sum(Points_w_x .* Points_w_x), ...
     sum(Points_w_x .* Points_w_y), ...
     sum(Points_w_x .* Points_w_z); ...
     sum(Points_w_x .* Points_w_y), ...
     sum(Points_w_y .* Points_w_y), ...
     sum(Points_w_y .* Points_w_z); ...
     sum(Points_w_x .* Points_w_z), ...
     sum(Points_w_y .* Points_w_z), ...
     sum(Points_w_z .* Points_w_z)];
[e_vector, ~] = eig(C);
Points_pca = Points_w_amend * e_vector;%把原模型投影到 PCA 主轴坐标系。

length_vertex = size(Points_w, 1);
repeat_t = floor(length_vertex / num_vertex_w);
Delta = 10 / Delta_num;

% Build all orientation-independent extraction material once.
rng(key_skm(repeat_t + 2));
index = randperm(length_vertex);
group_indices = zeros(num_vertex_w, repeat_t);
GG = cell(repeat_t, 1);
G_sparse = sparse(G);
for group = 1:repeat_t
    first = (group - 1) * num_vertex_w + 1;% 每个组的开始编号
    last = group * num_vertex_w;% 每个组的结束编号
    group_indices(:, group) = index(first:last);
    SKm_w = SKm_w_Gen(index_G, md, len_skm, S, ...
        index_sd, L, key_skm(group));
    Bm = Bm_Gen(len_skm, T, S, SKm_w);
    GG{group} = full(sparse(Bm) * G_sparse);
end

rng(key_skm(repeat_t + 3));
delta = Delta * rand(len_skm, repeat_t) - Delta / 2;

% PCA eigenvectors have an unavoidable sign ambiguity. Try all eight
% sign combinations and retain the orientation with the strongest
% cross-group watermark consensus.
sign_patterns = zeros(8, 3);
for pattern_index = 0:7
    for axis_index = 1:3
        sign_patterns(pattern_index + 1, axis_index) = ... % 读取整数 pattern_index 的第 axis_index 个二进制位，返回 0 或 1。
            2 * bitget(pattern_index, axis_index) - 1;
    end
end

best_score = -Inf;
w_aa = zeros(repeat_t, L);
w_a = ones(L, 1);
for pattern_index = 1:size(sign_patterns, 1)
    oriented = Points_pca .* sign_patterns(pattern_index, :);
    xyz_min = min(oriented);
    xyz_max = max(oriented);
    oriented = oriented - xyz_min + xyz_max;

    r_w = sqrt(sum(oriented .^ 2, 2)); % 计算当前方向对应的半径序列
    r_w = r_w / (mean(r_w) / 1000); % 归一化
    [candidate_votes, candidate_watermark, candidate_score] = ...
        extract_from_radius(r_w, group_indices, GG, A, delta, ...
        Delta, repeat_t, L);

    if candidate_score > best_score
        best_score = candidate_score;
        w_aa = candidate_votes;
        w_a = candidate_watermark;
    end
end
end

function [votes, watermark, score] = extract_from_radius( ... % 每个顶点块的水印，最终水影，各块水印的一致性分数
        r_w, group_indices, GG, A, delta, Delta, repeat_t, L)
votes = zeros(repeat_t, L);
for group = 1:repeat_t
    r_i = r_w(group_indices(:, group));
    rw = A' * r_i;
    rw_q = Delta * round((rw + delta(:, group)) / Delta) ...
        - delta(:, group);
    diff = rw - rw_q;
    votes(group, :) = sign(GG{group}' * diff)';
end

vote_sum = sum(votes, 1)'; % 按列求和
watermark = ones(L, 1);
watermark(vote_sum < 0) = -1;
score = mean(abs(vote_sum)) / repeat_t;
end
