import com.android.bundle.Commands.BuildApksResult;
import com.android.bundle.Devices.DeviceSpec;
import com.android.tools.build.bundletool.device.ApkMatcher;
import com.google.protobuf.DynamicMessage;
import com.google.protobuf.util.JsonFormat;
import java.nio.file.Files;
import java.nio.file.Path;

class SelectPlayApks {
    public static void main(String[] args) throws Exception {
        var table = DynamicMessage.newBuilder(BuildApksResult.getDescriptor());
        JsonFormat.parser().merge(Files.readString(Path.of(args[0])), table);
        var device = DeviceSpec.newBuilder();
        JsonFormat.parser().merge(Files.readString(Path.of(args[1])), device);
        var matcher = new ApkMatcher(device.build());
        for (var apk : matcher.getMatchingApks(BuildApksResult.parseFrom(table.build().toByteArray()))) {
            System.out.println(apk.getPath());
        }
    }
}
