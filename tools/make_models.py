#!/usr/bin/env python3
"""レールの板と架線の棒のメッシュ（.msh と .blob）と、それを使う .mdl を作る。

使い方: python3 tools/make_models.py（リポジトリの直下で）
板は長さ 2 m、棒は長さ 1 m で太さ 25 mm。どちらも Y 方向に置き、ゲームの中で長さだけを変えて使う。
「バニラの」と書いた値は、build 40464 のファイルから読んだもの。
"""
import pathlib
import struct

OUT = pathlib.Path(__file__).resolve().parent.parent / "content/hummer_one_click_tram/models"
HALF = 0.0125
HERE = "hummer_one_click_tram::/hummer_one_click_tram/models/"
STREET = "::/infrastructure/street/shared/mat/"

# 幅: バニラの道の型（*.street.lua）が、線路と舗装の模様を敷く大きさ size = { 2, 2 } の 1 枚分。
RAIL_WIDTH = 2
# 長さ: 同じ模様の 1 回り。1 枚の長さの上限 2 m とも同じなので、模様がほとんど縮まない。
RAIL_LENGTH = 2
# 高さ: 直線の板は、曲線の道の面より最大 3 mm 沈む（rails.lua の RAIL.error）。その上に、バニラの停留所の線路が道から離す 1 mm を残す。
RAIL_HEIGHT = 0.003 + 0.001
# 境界箱: 板の縁ちょうど。下は道の面まで取り、厚さ 0 の箱にしない。
RAIL_BOX = ((-RAIL_WIDTH / 2, -RAIL_LENGTH / 2, 0), (RAIL_WIDTH / 2, RAIL_LENGTH / 2, RAIL_HEIGHT))
# 重ね順: バニラの道と同じ 2 枚重ね。描く順は材質が持つ（舗装 order 5・線路 order 6）ので、ここもその順に並べ、高さは変えない。
RAIL_MATERIALS = (STREET + "new_tram_paving.mtl", STREET + "new_tram_track.mtl")
# 見える距離: 同じ材質で道の面に線路を敷く、バニラの停留所の部品（path_rep.mdl の 829.901）にそろえ、並べたときに片方だけ先に消えないようにする。
RAIL_VISIBLE = 830
# 架線の見える距離: 電柱（tram_pole.mdl は約 371 m）より先に消えなければよい。
WIRE_VISIBLE = 1000

ONE = "1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1"


def rod():
    """側面 4 枚。端は電柱か次の棒に隠れるので、ふたは作らない。"""
    vertices, triangles = [], []
    # (外向き, 横の向き)。横 × Y = 外向き になる組で、表が外を向く。
    for normal, side in (((0, 0, 1), (1, 0, 0)), ((1, 0, 0), (0, 0, -1)),
                         ((0, 0, -1), (-1, 0, 0)), ((-1, 0, 0), (0, 0, 1))):
        first = len(vertices)
        for across, along in ((-1, -0.5), (1, -0.5), (1, 0.5), (-1, 0.5)):
            position = [HALF * (normal[i] + across * side[i]) for i in range(3)]
            position[1] = along
            vertices.append((position, ((across + 1) / 2, along + 0.5), normal, (*side, 1)))
        triangles += [first, first + 1, first + 2, first, first + 2, first + 3]
    return vertices, triangles


def plate():
    """上を向いた 1 枚の板。模様は、バニラの線路のメッシュと同じく、U が進む向き（+Y）、V が +X から -X。"""
    vertices = []
    for across, along in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        position = (across * RAIL_WIDTH / 2, along * RAIL_LENGTH / 2, RAIL_HEIGHT)
        vertices.append((position, ((along + 1) / 2, (1 - across) / 2), (0, 0, 1), (0, 1, 0, 1)))
    return vertices, [0, 1, 2, 0, 2, 3]


def write_mesh(name, vertices, triangles):
    blob, attributes, indices = b"", {}, {}
    for attribute, slot, width in (("position", 0, 3), ("uv0", 1, 2), ("normal", 2, 3), ("tangent", 3, 4)):
        data = b"".join(struct.pack("<%df" % width, *vertex[slot]) for vertex in vertices)
        attributes[attribute] = "{ count = %d, numComp = %d, offset = %d }" % (len(data), width, len(blob))
        blob += data
    data = struct.pack("<%dI" % len(triangles), *triangles)
    for attribute in ("position", "uv0", "normal", "tangent"):
        indices[attribute] = "{ count = %d, offset = %d }" % (len(data), len(blob))
        blob += data
    text = "function data()\nreturn {\n\tsubMeshes = {\n\t\t{\n\t\t\tindices = {\n"
    text += "".join("\t\t\t\t%s = %s,\n" % (key, indices[key]) for key in sorted(indices))
    text += "\t\t\t},\n\t\t},\n\t},\n\tvertexAttr = {\n"
    text += "".join("\t\t%s = %s,\n" % (key, attributes[key]) for key in sorted(attributes))
    text += "\t},\n}\nend\n"
    (OUT / name).write_text(text)
    (OUT / (name + ".blob")).write_bytes(blob)


def write_model(name, size, visible, children):
    text = "function data()\nreturn {\n\tboundingInfo = {\n"
    text += "\t\tbbMax = { %g, %g, %g },\n" % size[1]
    text += "\t\tbbMin = { %g, %g, %g },\n\t},\n" % size[0]
    text += '\tcollider = { params = {}, type = "NONE" },\n\tlods = {\n\t\t{\n\t\t\tnode = {\n\t\t\t\tchildren = {\n'
    for material, mesh in children:
        text += '\t\t\t\t\t{ materials = { "%s" }, mesh = "%s", name = "%s", transf = { %s } },\n' % (
            material, mesh, material.rsplit("/", 1)[1][:-4], ONE)
    text += '\t\t\t\t},\n\t\t\t\tname = "RootNode",\n\t\t\t\ttransf = { %s },\n\t\t\t},\n' % ONE
    text += "\t\t\tvisibleFrom = 0,\n\t\t\tvisibleTo = %d,\n\t\t},\n\t},\n\tmetadata = {},\n\tversion = 2,\n}\nend\n" % visible
    (OUT / name).write_text(text)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    write_mesh("rail.msh", *plate())
    write_mesh("wire.msh", *rod())
    write_model("rail.mdl", RAIL_BOX, RAIL_VISIBLE, [(material, HERE + "rail.msh") for material in RAIL_MATERIALS])
    write_model("wire.mdl", ((-HALF, -0.5, -HALF), (HALF, 0.5, HALF)), WIRE_VISIBLE,
                [(STREET + "tram_cable.mtl", HERE + "wire.msh")])
