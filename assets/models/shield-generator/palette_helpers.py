"""Palette UV mapping copied from the excavator export kit; no export code."""
import mesh_kit as b

def _palette_uvs(me):
    """Map every face into the palette tile of its own material."""
    while me.uv_layers:
        me.uv_layers.remove(me.uv_layers[0])
    uv = me.uv_layers.new(name="PaletteUV")
    names = [m.name[3:] if m and m.name.startswith("FU_") else "steel" for m in me.materials]
    co = [v.co.copy() for v in me.vertices]
    lo = [min(c[a] for c in co) for a in range(3)]
    hi = [max(c[a] for c in co) for a in range(3)]
    for poly in me.polygons:
        color = names[poly.material_index] if poly.material_index < len(names) else "steel"
        idx = b.PALETTE_ORDER.index(color)
        cx, cy = idx % 4, idx // 4
        axes = sorted(range(3), key=lambda a: abs(poly.normal[a]))[:2]
        for li in poly.loop_indices:
            c = co[me.loops[li].vertex_index]
            fu = (c[axes[0]] - lo[axes[0]]) / max(0.001, hi[axes[0]] - lo[axes[0]])
            fv = (c[axes[1]] - lo[axes[1]]) / max(0.001, hi[axes[1]] - lo[axes[1]])
            uv.data[li].uv = ((cx + 0.1 + 0.8 * fu) / 4, (cy + 0.1 + 0.8 * fv) / 4)
