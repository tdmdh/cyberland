import QtQuick
import QtTest

Item {
    id: root
    width: 200; height: 60

    AgentLanes { id: lanes; active: false }

    function sess(k, state, events) {
        return { key: k, state: state, since: lanes.now - 30000, events: events || [] };
    }

    TestCase {
        name: "lanes"; when: windowShown

        function init() {
            lanes.active = false;
            lanes.sessions = [];
            lanes.now = 1000000;
        }

        // Now is the right edge; a span ago (or older) is the left.
        function test_time_maps_to_x() {
            compare(lanes.xAt(lanes.now), lanes.width);
            compare(lanes.xAt(lanes.now - lanes.span), 0);
            compare(lanes.xAt(lanes.now - lanes.span * 3), 0);
            fuzzyCompare(lanes.xAt(lanes.now - lanes.span / 2), lanes.width / 2, 1e-6);
        }

        // A 2-minute build must not dwarf a 40ms read off the lane.
        function test_ticks_are_log_scaled_and_capped() {
            lanes.sessions = [sess("a", "RUN")];
            verify(lanes.tickH(40) < lanes.tickH(120000));
            verify(lanes.tickH(1e9) <= lanes.laneH);
        }

        function test_four_lanes_at_most_and_they_fit() {
            lanes.sessions = [sess("a", "RUN"), sess("b", "RUN"), sess("c", "WAITING"), sess("d", "THINKING"), sess("e", "RUN")];
            compare(lanes.shown.length, 4);
            verify(4 * lanes.laneH + 3 * lanes.laneGap <= lanes.height + 1e-6);
        }

        // On screen only while agents work; hidden, `now` must not step.
        function test_inactive_never_ticks() {
            lanes.sessions = [sess("a", "RUN")];
            const before = lanes.now;
            wait(300);
            compare(lanes.now, before);
        }
    }
}
