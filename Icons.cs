using System;
using System.IO;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Linq;
using Drawing = System.Drawing;

namespace LumaDeckApp
{
    internal static class AppGlyphs
    {
        internal const string Settings = "\uE713";
        internal const string Close = "\uE8BB";
        internal const string Minimize = "\uE921";
        internal const string Maximize = "\uE922";
        internal const string Refresh = "\uE72C";
        internal const string Undo = "\uE7A7";
        internal const string Display = "\uE7F4";
        internal const string Brightness = "\uE706";
        internal const string Info = "\uE946";
        internal const string Log = "\uE8A5";
        internal const string Exit = "\uE7E8";
        internal const string More = "\uE712";
        internal const string ChevronDown = "\uE70D";

        internal static readonly FontFamily FontFamily =
            new FontFamily("Segoe Fluent Icons, Segoe MDL2 Assets");

        internal static UIElement BuildIcon(string glyph, double size)
        {
            return new Viewbox
            {
                Width = size,
                Height = size,
                Stretch = Stretch.Uniform,
                Child = new TextBlock
                {
                    Text = glyph ?? string.Empty,
                    FontFamily = FontFamily,
                    FontSize = size,
                    FontWeight = FontWeights.Normal,
                    TextAlignment = TextAlignment.Center,
                    VerticalAlignment = VerticalAlignment.Center
                }
            };
        }
    }

    internal static class AppIcons
    {
        private const string IdleIconResource =
            "LumaDeckApp.assets.lumen-tray.ico";
        private const string WritingIconResource =
            "LumaDeckApp.assets.lumen-tray-writing.ico";
        private const string UnavailableIconResource =
            "LumaDeckApp.assets.lumen-tray-unavailable.ico";

        internal static Drawing.Icon LoadTrayIcon()
        {
            return LoadTrayIcon(TrayIconState.Idle);
        }

        internal static Drawing.Icon LoadTrayIcon(TrayIconState state)
        {
            return LoadTrayIcon(
                state,
                System.Windows.Forms.SystemInformation.SmallIconSize.Width);
        }

        internal static Drawing.Icon LoadTrayIcon(
            TrayIconState state,
            int size)
        {
            var resourceName = state == TrayIconState.Writing
                ? WritingIconResource
                : state == TrayIconState.Unavailable
                    ? UnavailableIconResource
                    : IdleIconResource;
            return LoadEmbeddedDrawingIcon(resourceName, size) ??
                (Drawing.Icon)Drawing.SystemIcons.Application.Clone();
        }

        internal static ImageSource LoadWindowIcon()
        {
            using (var stream = OpenEmbeddedIcon(IdleIconResource))
            {
                if (stream == null)
                {
                    return null;
                }

                var decoder = BitmapDecoder.Create(stream, BitmapCreateOptions.PreservePixelFormat, BitmapCacheOption.OnLoad);
                var frame = decoder.Frames
                    .OrderByDescending(item =>
                        item.PixelWidth * item.PixelHeight)
                    .FirstOrDefault();
                if (frame != null)
                {
                    frame.Freeze();
                }

                return frame;
            }
        }

        private static Drawing.Icon LoadEmbeddedDrawingIcon(
            string resourceName,
            int size)
        {
            using (var stream = OpenEmbeddedIconFrame(
                resourceName,
                Math.Max(1, size)))
            {
                if (stream == null)
                {
                    return null;
                }

                var requestedSize = Math.Max(1, size);
                using (var icon = new Drawing.Icon(
                    stream,
                    requestedSize,
                    requestedSize))
                {
                    return (Drawing.Icon)icon.Clone();
                }
            }
        }

        private static Stream OpenEmbeddedIconFrame(
            string resourceName,
            int requestedSize)
        {
            using (var source = OpenEmbeddedIcon(resourceName))
            {
                if (source == null)
                {
                    return null;
                }

                using (var reader = new BinaryReader(source))
                {
                    if (reader.ReadUInt16() != 0 ||
                        reader.ReadUInt16() != 1)
                    {
                        return null;
                    }

                    var count = reader.ReadUInt16();
                    byte[] selectedEntry = null;
                    byte[] selectedPayload = null;
                    for (var index = 0; index < count; index += 1)
                    {
                        source.Position = 6 + (index * 16);
                        var entry = reader.ReadBytes(16);
                        var width = entry[0] == 0 ? 256 : entry[0];
                        var height = entry[1] == 0 ? 256 : entry[1];
                        if (width != requestedSize ||
                            height != requestedSize)
                        {
                            continue;
                        }

                        var payloadLength =
                            BitConverter.ToUInt32(entry, 8);
                        var payloadOffset =
                            BitConverter.ToUInt32(entry, 12);
                        source.Position = payloadOffset;
                        selectedEntry = entry;
                        selectedPayload = reader.ReadBytes(
                            checked((int)payloadLength));
                        break;
                    }

                    if (selectedEntry == null ||
                        selectedPayload == null)
                    {
                        return null;
                    }

                    var frame = new MemoryStream();
                    var writer = new BinaryWriter(frame);
                    writer.Write((ushort)0);
                    writer.Write((ushort)1);
                    writer.Write((ushort)1);
                    writer.Write(selectedEntry, 0, 12);
                    writer.Write((uint)22);
                    writer.Write(selectedPayload);
                    writer.Flush();
                    frame.Position = 0;
                    return frame;
                }
            }
        }

        private static Stream OpenEmbeddedIcon(string resourceName)
        {
            return typeof(AppIcons).Assembly.GetManifestResourceStream(
                resourceName);
        }
    }
}
