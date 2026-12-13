import QtQuick
import QtTest

Item {
    width: 60; height: 30

    CavaBars { id: bars; count: 6; maxH: 14; levels: [0, 0, 0, 0, 0, 0] }

    function heights() {
        const out = [];
        for (let i = 0; i < bars.children.length; ++i)
            if (bars.children[i].width === bars.barW) out.push(bars.children[i].height);
        return out;
    }

    TestCase {
        name: "cavabars"; when: windowShown

        function test_follows_levels() {
            compare(heights().length, 6);
            bars.levels = [100, 50, 0, 100, 50, 0];
            tryCompare(bars.children[0], "height", 14);
            tryCompare(bars.children[2], "height", 2.5);
        }
    }
}
