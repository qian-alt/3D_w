function SKm_w = SKm_w_Gen(index_G, md, len_skm, S, index_sd, L, key_skm)% 为每个秘密投影方向选择LUT索引
% 记录 A 中每个检测方向在 SD_w 中的位置
rng(key_skm);
SKm_w = zeros(len_skm*S,1);
section = floor(md/len_skm);
flag = 1;
h = 1;%寻找 index_sd 中的第几个秘密方向
k = 1;%记录到第几个指纹比特
for i = 1 : md
    if i <= section * len_skm
        source = find(index_G == h);
        ind = randperm(length(source));
        if index_sd(k) == i
            for j = 1:S
                % SKm((i-1)*S+j) = source(ind(j));
                SKm_w((k-1)*S+j) = source(ind(j));
            end
            if k < len_skm
                k = k+1;
            end
        end
        if h <= L && mod(i,section) == 0 && flag == 1
            h = h + 1;
        end
        if h > L || flag == 0
            h = ceil(rand()*L);
            flag = 0;
        end
%     else
%         SKm((i-1)*S+1:i*S) = randperm(T, S);
    end
end

end