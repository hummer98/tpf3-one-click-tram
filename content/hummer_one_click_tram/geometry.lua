-- 位置と向きの計算だけ。ゲームの API は使わない。
-- 行列は、ゲームと同じ 16 個の数（列ごと。13〜15 番目が位置）。
local M = {}

function M.finite(n)
	return type(n) == "number" and n == n and n < math.huge and n > -math.huge
end

local IDENTITY = {1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1}

-- 行列でないものは nil。transf が無い（nil）ときだけ、動かさない行列とみなす。
function M.matrix(value)
	if value == nil then return IDENTITY end
	if type(value) ~= "table" then return nil end
	for i = 1, 16 do
		if not M.finite(value[i]) then return nil end
	end
	return value
end

function M.multiply(a, b)
	local out = {}
	for col = 0, 3 do
		for row = 1, 4 do
			local sum = 0
			for k = 0, 3 do sum = sum + a[k * 4 + row] * b[col * 4 + k + 1] end
			out[col * 4 + row] = sum
		end
	end
	return out
end

function M.direction(m, v)
	return {
		m[1] * v[1] + m[5] * v[2] + m[9] * v[3],
		m[2] * v[1] + m[6] * v[2] + m[10] * v[3],
		m[3] * v[1] + m[7] * v[2] + m[11] * v[3],
	}
end

function M.point(m, p)
	local d = M.direction(m, p)
	return {d[1] + m[13], d[2] + m[14], d[3] + m[15]}
end

local function cross(a, b)
	return {a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1]}
end

-- 部品の行列の逆。つぶれた行列（体積 0）は nil。
function M.inverse(m)
	local x, y, z = {m[1], m[2], m[3]}, {m[5], m[6], m[7]}, {m[9], m[10], m[11]}
	local yz, zx, xy = cross(y, z), cross(z, x), cross(x, y)
	local volume = x[1] * yz[1] + x[2] * yz[2] + x[3] * yz[3]
	if math.abs(volume) < 1e-9 then return nil end
	local out = {}
	for i = 1, 3 do
		out[(i - 1) * 4 + 1] = yz[i] / volume
		out[(i - 1) * 4 + 2] = zx[i] / volume
		out[(i - 1) * 4 + 3] = xy[i] / volume
		out[(i - 1) * 4 + 4] = 0
	end
	local back = M.direction({out[1], out[2], out[3], 0, out[5], out[6], out[7], 0, out[9], out[10], out[11], 0},
		{m[13], m[14], m[15]})
	out[13], out[14], out[15], out[16] = -back[1], -back[2], -back[3], 1
	return out
end

function M.distance(a, b)
	local x, y, z = a[1] - b[1], a[2] - b[2], a[3] - b[3]
	return math.sqrt(x * x + y * y + z * z)
end

function M.flatDistance(a, b)
	local x, y = a[1] - b[1], a[2] - b[2]
	return math.sqrt(x * x + y * y)
end

-- 曲線 = {始まり, 始まりの接線, 終わり, 終わりの接線}（Hermite）。
function M.at(curve, u)
	local u2, u3 = u * u, u * u * u
	local a, b, c, d = 2 * u3 - 3 * u2 + 1, u3 - 2 * u2 + u, 3 * u2 - 2 * u3, u3 - u2
	local out = {}
	for i = 1, 3 do
		out[i] = a * curve[1][i] + b * curve[2][i] + c * curve[3][i] + d * curve[4][i]
	end
	return out
end

function M.moved(m, curve)
	return {M.point(m, curve[1]), M.direction(m, curve[2]), M.point(m, curve[3]), M.direction(m, curve[4])}
end

M.LENGTH_STEPS = 16

function M.curveLength(curve)
	local sum, before = 0, M.at(curve, 0)
	for i = 1, M.LENGTH_STEPS do
		local here = M.at(curve, i / M.LENGTH_STEPS)
		sum = sum + M.distance(before, here)
		before = here
	end
	return sum
end

-- 曲線を短い折れ線にする。step ごとの間隔なら、距離の誤差は 1 mm に届かない。
function M.polyline(curve, step)
	local n = math.max(M.LENGTH_STEPS, math.ceil(M.curveLength(curve) / (step or 0.5)))
	local points = {}
	for i = 0, n do points[i + 1] = M.at(curve, i / n) end
	return points
end

-- 点から線分まで。flat なら高さを見ない。2 つ目の戻り値は、線分の上の一番近い点。
function M.toSegment(p, a, b, flat)
	local dx, dy, dz = b[1] - a[1], b[2] - a[2], flat and 0 or b[3] - a[3]
	local px, py, pz = p[1] - a[1], p[2] - a[2], flat and 0 or p[3] - a[3]
	local size = dx * dx + dy * dy + dz * dz
	local u = size > 0 and math.max(0, math.min(1, (px * dx + py * dy + pz * dz) / size)) or 0
	local near = {a[1] + u * (b[1] - a[1]), a[2] + u * (b[2] - a[2]), a[3] + u * (b[3] - a[3])}
	return (flat and M.flatDistance or M.distance)(p, near), near
end

function M.toPolyline(p, points, flat)
	local best, where = math.huge, nil
	for i = 2, #points do
		local d, near = M.toSegment(p, points[i - 1], points[i], flat)
		if d < best then best, where = d, near end
	end
	return best, where
end

-- a から b へ伸びる部品の置き方。Y が進む向き、meshLength は部品のもとの長さ。
function M.along(a, b, meshLength, overlap, lift)
	local length = M.distance(a, b)
	if length < 1e-4 then return nil end
	local y = {(b[1] - a[1]) / length, (b[2] - a[2]) / length, (b[3] - a[3]) / length}
	local flat = math.sqrt(y[1] * y[1] + y[2] * y[2])
	local x = flat > 1e-6 and {y[2] / flat, -y[1] / flat, 0} or {1, 0, 0}
	local z = cross(x, y)
	local s = (length + (overlap or 0)) / meshLength
	return {
		x[1], x[2], x[3], 0,
		y[1] * s, y[2] * s, y[3] * s, 0,
		z[1], z[2], z[3], 0,
		(a[1] + b[1]) / 2, (a[2] + b[2]) / 2, (a[3] + b[3]) / 2 + (lift or 0), 1,
	}
end

return M
