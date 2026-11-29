-- Small vector, quaternion and rigid transform helpers for the personal link.
-- Vectors are { x, y, z }, quaternions { i, j, k, r }, transforms { p = vector, q = quaternion }.
local M = {}

function M.v(x, y, z) return { x, y, z } end
function M.add(a, b) return { a[1] + b[1], a[2] + b[2], a[3] + b[3] } end
function M.sub(a, b) return { a[1] - b[1], a[2] - b[2], a[3] - b[3] } end
function M.scale(a, s) return { a[1] * s, a[2] * s, a[3] * s } end
function M.dot(a, b) return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end
function M.cross(a, b)
    return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] }
end
function M.len(a) return math.sqrt(a[1] * a[1] + a[2] * a[2] + a[3] * a[3]) end
function M.dist(a, b) return M.len(M.sub(a, b)) end
function M.lerp(a, b, t) return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t } end

function M.norm(a, fallback)
    local l = M.len(a)
    if l < 1e-9 then return fallback or { 1, 0, 0 } end
    return { a[1] / l, a[2] / l, a[3] / l }
end

function M.qnorm(q)
    local l = math.sqrt(q[1] * q[1] + q[2] * q[2] + q[3] * q[3] + q[4] * q[4])
    if l < 1e-9 then return { 0, 0, 0, 1 } end
    return { q[1] / l, q[2] / l, q[3] / l, q[4] / l }
end

function M.qmul(a, b)
    return {
        a[4] * b[1] + a[1] * b[4] + a[2] * b[3] - a[3] * b[2],
        a[4] * b[2] - a[1] * b[3] + a[2] * b[4] + a[3] * b[1],
        a[4] * b[3] + a[1] * b[2] - a[2] * b[1] + a[3] * b[4],
        a[4] * b[4] - a[1] * b[1] - a[2] * b[2] - a[3] * b[3],
    }
end

function M.qconj(q) return { -q[1], -q[2], -q[3], q[4] } end

function M.qrot(q, v)
    local x, y, z, w = q[1], q[2], q[3], q[4]
    local tx = 2 * (y * v[3] - z * v[2])
    local ty = 2 * (z * v[1] - x * v[3])
    local tz = 2 * (x * v[2] - y * v[1])
    return {
        v[1] + w * tx + (y * tz - z * ty),
        v[2] + w * ty + (z * tx - x * tz),
        v[3] + w * tz + (x * ty - y * tx),
    }
end

-- The rotation whose columns are the orthonormal axes x, y, z.
function M.qbasis(x, y, z)
    local m00, m11, m22 = x[1], y[2], z[3]
    local trace = m00 + m11 + m22
    local q
    if trace > 0 then
        local s = math.sqrt(trace + 1) * 2
        q = { (y[3] - z[2]) / s, (z[1] - x[3]) / s, (x[2] - y[1]) / s, 0.25 * s }
    elseif m00 > m11 and m00 > m22 then
        local s = math.sqrt(1 + m00 - m11 - m22) * 2
        q = { 0.25 * s, (y[1] + x[2]) / s, (z[1] + x[3]) / s, (y[3] - z[2]) / s }
    elseif m11 > m22 then
        local s = math.sqrt(1 + m11 - m00 - m22) * 2
        q = { (y[1] + x[2]) / s, 0.25 * s, (z[2] + y[3]) / s, (z[1] - x[3]) / s }
    else
        local s = math.sqrt(1 + m22 - m00 - m11) * 2
        q = { (z[1] + x[3]) / s, (z[2] + y[3]) / s, 0.25 * s, (x[2] - y[1]) / s }
    end
    return M.qnorm(q)
end

-- A frame whose X axis is `x` and whose Y axis is as close to `up` as X allows.
function M.qlook(x, up)
    x = M.norm(x)
    local y = M.sub(up, M.scale(x, M.dot(up, x)))
    if M.len(y) < 1e-6 then
        y = math.abs(x[3]) < 0.9 and { 0, 0, 1 } or { 0, 1, 0 }
        y = M.sub(y, M.scale(x, M.dot(y, x)))
    end
    y = M.norm(y)
    return M.qbasis(x, y, M.cross(x, y))
end

function M.qslerp(a, b, t)
    local d = a[1] * b[1] + a[2] * b[2] + a[3] * b[3] + a[4] * b[4]
    if d < 0 then
        b = { -b[1], -b[2], -b[3], -b[4] }
        d = -d
    end
    if d > 0.9995 then
        return M.qnorm({ a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t,
            a[4] + (b[4] - a[4]) * t })
    end
    local theta = math.acos(d)
    local s = math.sin(theta)
    local wa, wb = math.sin((1 - t) * theta) / s, math.sin(t * theta) / s
    return { a[1] * wa + b[1] * wb, a[2] * wa + b[2] * wb, a[3] * wa + b[3] * wb, a[4] * wa + b[4] * wb }
end

function M.t(p, q) return { p = p, q = M.qnorm(q) } end
function M.tmul(a, b) return { p = M.add(a.p, M.qrot(a.q, b.p)), q = M.qmul(a.q, b.q) } end
function M.tinv(a)
    local q = M.qconj(a.q)
    return { p = M.scale(M.qrot(q, a.p), -1), q = q }
end
function M.tpoint(a, v) return M.add(a.p, M.qrot(a.q, v)) end
function M.tlerp(a, b, t) return { p = M.lerp(a.p, b.p, t), q = M.qslerp(a.q, b.q, t) } end

function M.smooth(t)
    if t <= 0 then return 0 end
    if t >= 1 then return 1 end
    return t * t * (3 - 2 * t)
end

function M.clamp(x, lo, hi)
    if x < lo then return lo end
    if x > hi then return hi end
    return x
end

return M
