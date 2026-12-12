"""Write the mocap ground truth of a TUM-VI bag (/vrpn_client/raw_transform) in TUM trajectory format."""
import sys

import rosbag


def main(bag_path, out_path, topic="/vrpn_client/raw_transform"):
    count = 0
    with rosbag.Bag(bag_path) as bag, open(out_path, "w", encoding="utf-8") as out:
        for _, msg, _ in bag.read_messages(topics=[topic]):
            t = msg.transform.translation
            q = msg.transform.rotation
            out.write("%.9f %.6f %.6f %.6f %.6f %.6f %.6f %.6f\n" % (
                msg.header.stamp.to_sec(), t.x, t.y, t.z, q.x, q.y, q.z, q.w))
            count += 1
    print("[demo] ground truth: %d poses from %s" % (count, topic))
    return 0 if count > 0 else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1], sys.argv[2]))
