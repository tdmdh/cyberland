// One surface on the GPU, for the length of a drag. Veusz draws 3D on the
// CPU at ~60 ms a frame; this turns the same mesh (from `plot serve`'s
// `mesh`, in Veusz's plot cube, in Veusz's viridis) at the display's rate,
// and on release the paper's next Veusz render takes over.
//
// It copies Veusz's camera so the hand-over does not jump: the scene turns
// by Ry(turn)·Rx(tilt) in Veusz's frame (z away from the viewer), which in
// Qt Quick 3D's frame (z towards it) is Ry(-turn)·Rx(-tilt); the camera sits
// 5 units out with a 90° field of view; and, as Veusz does, the projected
// cube is then scaled and centred to fill the panel -- a 2D fit, done here
// in the camera's projection.
import QtQuick
import QtQuick3D
import QtQuick3D.Helpers

Item {
    id: g

    property var   mesh: null           // { pos, rgb, idx }
    property real  tilt: -30
    property real  turn: 35
    property color ink: "white"
    readonly property real fill: 0.80   // the cube's share of the panel; Veusz leaves room for labels (matched by eye)

    // The mesh as Qt Quick 3D lists, built once per figure, not per frame.
    readonly property var positions: {
        const p = g.mesh ? g.mesh.pos : [], out = [];
        for (let i = 0; i < p.length; i += 3) out.push(Qt.vector3d(p[i], p[i + 1], p[i + 2]));
        return out;
    }
    readonly property var colors: {
        const c = g.mesh ? g.mesh.rgb : [], out = [];
        for (let i = 0; i < c.length; i += 3) out.push(Qt.vector4d(c[i], c[i + 1], c[i + 2], 1));
        return out;
    }

    // Where the eight corners land on screen, for the fit.
    readonly property var fit: {
        const a = -g.tilt * Math.PI / 180, b = -g.turn * Math.PI / 180;
        const ca = Math.cos(a), sa = Math.sin(a), cb = Math.cos(b), sb = Math.sin(b);
        const w = g.width, h = g.height;
        let x0 = 1e9, x1 = -1e9, y0 = 1e9, y1 = -1e9;
        for (const cx of [-0.5, 0.5]) for (const cy of [-0.5, 0.5]) for (const cz of [-0.5, 0.5]) {
            const y = ca * cy - sa * cz, z1 = sa * cy + ca * cz;      // Rx
            const x = cb * cx + sb * z1, z = -sb * cx + cb * z1;      // then Ry
            const d = 5 - z, px = w / 2 + x / d * h / 2, py = h / 2 - y / d * h / 2;
            x0 = Math.min(x0, px); x1 = Math.max(x1, px); y0 = Math.min(y0, py); y1 = Math.max(y1, py);
        }
        const s = g.fill * Math.min(w / Math.max(1, x1 - x0), h / Math.max(1, y1 - y0));
        return { s: s, tx: w / 2 - s * (x0 + x1) / 2, ty: h / 2 - s * (y0 + y1) / 2 };
    }

    // The fit lives in the camera, not in the view's geometry: a View3D that
    // changes size reallocates its render target (MSAA too) -- on every mouse
    // move, which is what made the drag lag. The view stays the panel's size;
    // the projection is the 90° perspective followed by the fit's scale and
    // shift, done in normalised device coordinates. Same picture, no resize.
    readonly property matrix4x4 projection: {
        const w = Math.max(1, g.width), h = Math.max(1, g.height), f = g.fit;
        const near = 0.1, far = 50, aspect = w / h;
        const ox = (f.s * w / 2 + f.tx - w / 2) / (w / 2);       // px' = s·px + tx, in NDC
        const oy = (h / 2 - f.s * h / 2 - f.ty) / (h / 2);       // (screen y runs down, NDC y up)
        return Qt.matrix4x4(f.s / aspect, 0, -ox, 0,
                            0, f.s, -oy, 0,
                            0, 0, (far + near) / (near - far), 2 * far * near / (near - far),
                            0, 0, -1, 0);
    }

    View3D {
        anchors.fill: parent
        environment: SceneEnvironment {
            backgroundMode: SceneEnvironment.Transparent
            antialiasingMode: SceneEnvironment.MSAA
            antialiasingQuality: SceneEnvironment.High
        }
        CustomCamera {
            position: Qt.vector3d(0, 0, 5)
            projection: g.projection
        }
        DirectionalLight { eulerRotation.x: -35; eulerRotation.y: -25; brightness: 1.5 }
        DirectionalLight { eulerRotation.x: 40; eulerRotation.y: 150; brightness: 0.7 }

        // The turn as an explicit quaternion: Ry(-turn)·Rx(-tilt), the same
        // matrix as `fit` above (Euler angles leave the order to Qt).
        Node {
            rotation: {
                const a = -g.tilt * Math.PI / 360, b = -g.turn * Math.PI / 360;
                return Qt.quaternion(Math.cos(b) * Math.cos(a), Math.cos(b) * Math.sin(a),
                                     Math.sin(b) * Math.cos(a), -Math.sin(b) * Math.sin(a));
            }
            Node {
                Model {
                    geometry: ProceduralMesh {
                        positions: g.positions
                        colors: g.colors
                        indexes: g.mesh ? g.mesh.idx : []
                    }
                    materials: PrincipledMaterial {
                        vertexColorsEnabled: true
                        cullMode: Material.NoCulling
                        roughness: 0.7
                        metalness: 0
                    }
                }
                Model {      // the plot cube's edges, in the paper's ink
                    geometry: ProceduralMesh {
                        primitiveMode: ProceduralMesh.Lines
                        positions: {
                            const e = [], c = [-0.5, 0.5];
                            for (const a of c) for (const b of c) {
                                e.push(Qt.vector3d(-0.5, a, b), Qt.vector3d(0.5, a, b));
                                e.push(Qt.vector3d(a, -0.5, b), Qt.vector3d(a, 0.5, b));
                                e.push(Qt.vector3d(a, b, -0.5), Qt.vector3d(a, b, 0.5));
                            }
                            return e;
                        }
                    }
                    materials: PrincipledMaterial {
                        baseColor: g.ink
                        lighting: PrincipledMaterial.NoLighting
                        opacity: 0.6
                    }
                }
            }
        }
    }
}
