function u = Key_Stream_Uniform(value)
%KEY_STREAM_UNIFORM Map a 53-bit stream value into the open unit interval.

if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value == floor(value) && value >= 0 && ...
        value <= 2^53 - 1)
    error("hierarchical:InvalidKeyStreamUniform", ...
        "Value must be an integer from 0 through 2^53-1.");
end

u = (double(value) + 0.5) / 2^53;
u = min(u, 1 - eps(1) / 2);
end
