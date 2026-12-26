// Русский перевод Resistance: Fall of Man - установщик. Читает ВАШ game.psarc (не изменяя его) и по файлу различий perevod.bin
// создаёт в папке mods\Russian копию архива с русскими текстами и шрифтами. Данных игры в комплекте нет.
// C# 5: собирается компилятором, который встроен в Windows (Add-Type в PowerShell 5.1).
using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Security.Cryptography;
using System.Text;

public class RusException : Exception { public RusException(string m) : base(m) { } }

public class RusFile
{
    public string Name, Cache; public int SrcSize, DstSize; public byte[] SrcMd5, DstMd5;
    public List<int[]> Ops = new List<int[]>();                    // {offset of the new bytes in Data, their count, copy from, copy count}
    public byte[] Data;

    public byte[] Apply(byte[] src)
    {
        byte[] r = new byte[DstSize]; int o = 0;
        foreach (int[] p in Ops)
        {
            Buffer.BlockCopy(Data, p[0], r, o, p[1]); o += p[1];
            Buffer.BlockCopy(src, p[2], r, o, p[3]); o += p[3];
        }
        if (o != DstSize || !RusPatch.Same(RusPatch.Md5(r), DstMd5)) throw new RusException("Не удалось собрать файл " + Name);
        return r;
    }
}

public class RusArchive : IDisposable
{
    public FileStream F; public byte[] Toc; public int TocLen, N; public long[] Size, Off; public int[] Zi; public List<int> Z = new List<int>(); public string[] Names;
    public const int Block = 65536;
    static long Be(byte[] b, int o, int n) { long v = 0; for (int i = 0; i < n; i++) v = v << 8 | b[o + i]; return v; }

    public RusArchive(string path)
    {
        F = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite, 1 << 16);
        byte[] h = Get(0, 32);
        if (Encoding.ASCII.GetString(h, 0, 4) != "PSAR" || Encoding.ASCII.GetString(h, 8, 4) != "zlib" || Be(h, 16, 4) != 30 || Be(h, 24, 4) != Block)
        { F.Dispose(); throw new RusException("Неизвестный формат архива: " + path); }
        TocLen = (int)Be(h, 12, 4); N = (int)Be(h, 20, 4); Toc = Get(0, TocLen);
        Size = new long[N]; Off = new long[N]; Zi = new int[N];
        for (int i = 0; i < N; i++) { int o = 32 + 30 * i; Zi[i] = (int)Be(Toc, o + 16, 4); Size[i] = Be(Toc, o + 20, 5); Off[i] = Be(Toc, o + 25, 5); }
        for (int o = 32 + 30 * N; o + 1 < TocLen; o += 2) Z.Add(Toc[o] << 8 | Toc[o + 1]);
        string[] n = Encoding.UTF8.GetString(Read(0)).Split('\n'); Names = new string[n.Length + 1]; Names[0] = "";
        for (int i = 0; i < n.Length; i++) Names[i + 1] = n[i].Trim('\r', '\0');
    }

    public void Dispose() { F.Dispose(); }

    public byte[] Get(long off, int n)
    {
        byte[] b = new byte[n]; F.Position = off; int o = 0;
        while (o < n) { int k = F.Read(b, o, n - o); if (k <= 0) throw new RusException("Архив игры обрывается раньше времени."); o += k; }
        return b;
    }

    public byte[] Read(int i)
    {
        byte[] r = new byte[Size[i]]; int o = 0, zi = Zi[i]; long at = Off[i];
        while (o < r.Length)
        {
            int left = Math.Min(Block, r.Length - o), n = Z[zi++]; if (n == 0) n = Block;
            if (n > left) { if (left < Block && n == Block) n = left; }
            byte[] b = Get(at, n); at += n;
            if (n == left && !(b.Length > 1 && b[0] == 0x78 && (b[0] * 256 + b[1]) % 31 == 0)) { Buffer.BlockCopy(b, 0, r, o, left); o += left; continue; }
            using (DeflateStream d = new DeflateStream(new MemoryStream(b, 2, n - 2), CompressionMode.Decompress))
            {
                int e = o + left; while (o < e) { int k = d.Read(r, o, e - o); if (k <= 0) throw new RusException("Архив игры повреждён."); o += k; }
            }
        }
        return r;
    }

    public int Find(string name) { int i = Array.IndexOf(Names, name); if (i < 0) throw new RusException("В архиве игры нет файла " + name); return i; }
}

public static class RusPatch
{
    public const int Slack = 0x10000;
    public static byte[] Md5(byte[] b) { using (MD5 m = MD5.Create()) return m.ComputeHash(b); }
    public static bool Same(byte[] a, byte[] b) { if (a.Length != b.Length) return false; for (int i = 0; i < a.Length; i++) if (a[i] != b[i]) return false; return true; }

    public static long GameSize; public static byte[] GameToc; public static string Version;

    public static List<RusFile> Load(string path)
    {
        byte[] all = File.ReadAllBytes(path); byte[] body = new byte[Math.Max(0, all.Length - 16)], sum = new byte[16];
        if (all.Length < 64) throw new RusException("Файл perevod.bin повреждён: распакуйте архив с переводом заново.");
        Buffer.BlockCopy(all, 0, body, 0, body.Length); Buffer.BlockCopy(all, body.Length, sum, 0, 16);
        if (!Same(Md5(body), sum)) throw new RusException("Файл perevod.bin повреждён: распакуйте архив с переводом заново.");
        List<RusFile> r = new List<RusFile>();
        using (BinaryReader b = new BinaryReader(new MemoryStream(body), Encoding.UTF8))
        {
            if (Encoding.ASCII.GetString(b.ReadBytes(8)) != "RFOMRUS1") throw new RusException("Неизвестный формат perevod.bin.");
            Version = Str(b); GameSize = b.ReadInt64(); GameToc = b.ReadBytes(16); int n = b.ReadInt32();
            for (int i = 0; i < n; i++)
            {
                RusFile f = new RusFile(); f.Name = Str(b); f.Cache = Str(b); f.SrcSize = b.ReadInt32(); f.SrcMd5 = b.ReadBytes(16); f.DstSize = b.ReadInt32(); f.DstMd5 = b.ReadBytes(16);
                int k = b.ReadInt32(), at = 0; for (int j = 0; j < k; j++) { int l = b.ReadInt32(), o = b.ReadInt32(), c = b.ReadInt32(); f.Ops.Add(new int[] { at, l, o, c }); at += l; }
                f.Data = b.ReadBytes(at); r.Add(f);
            }
        }
        return r;
    }

    static string Str(BinaryReader b) { return Encoding.UTF8.GetString(b.ReadBytes(b.ReadUInt16())); }

    public static RusArchive OpenGame(string path)
    {
        if (new FileInfo(path).Length != GameSize) throw new RusException("Эта версия игры не подходит. Нужен американский диск BCUS98107 версии 1.00 (его же требует порт).");
        RusArchive a = new RusArchive(path);
        if (!Same(Md5(a.Toc), GameToc)) { a.Dispose(); throw new RusException("Файл game.psarc отличается от оригинального. Нужен неизменённый американский диск BCUS98107 версии 1.00."); }
        return a;
    }

    public static void Check(string game, string bin) { Load(bin); using (RusArchive a = OpenGame(game)) { } }      // right version of the game?

    static byte[] Original(RusArchive a, RusFile f)
    {
        byte[] b = a.Read(a.Find(f.Name));
        if (b.Length != f.SrcSize || !Same(Md5(b), f.SrcMd5)) throw new RusException("Файл " + f.Name + " в вашей копии игры отличается от оригинального.");
        return b;
    }

    static byte[] Pack(byte[] d, int o, int n)                           // one zlib block, or the bytes as they are if that is not longer
    {
        MemoryStream m = new MemoryStream(); m.WriteByte(0x78); m.WriteByte(0x9C);
        using (DeflateStream z = new DeflateStream(m, CompressionLevel.Optimal, true)) z.Write(d, o, n);
        uint a = 1, b = 0; for (int i = 0; i < n; i++) { a = (a + d[o + i]) % 65521; b = (b + a) % 65521; }
        uint s = b << 16 | a; m.WriteByte((byte)(s >> 24)); m.WriteByte((byte)(s >> 16)); m.WriteByte((byte)(s >> 8)); m.WriteByte((byte)s);
        if (m.Length < n) return m.ToArray();
        byte[] r = new byte[n]; Buffer.BlockCopy(d, o, r, 0, n); return r;
    }

    static void Put(byte[] b, int o, int n, long v) { for (int i = n - 1; i >= 0; i--) { b[o + i] = (byte)v; v >>= 8; } }

    // Builds folder\game.psarc and folder\cache\*. Layout of the copy: new table, free space, the old data unchanged, the Russian files at the end.
    public static int Build(string game, string bin, string folder, Action<int> progress)
    {
        List<RusFile> files = Load(bin); string dst = Path.Combine(folder, "game.psarc"), mark = Path.Combine(folder, "copy.ok");
        using (RusArchive a = OpenGame(game))
        {
            List<byte[]> made = new List<byte[]>(); foreach (RusFile f in files) made.Add(f.Apply(Original(a, f)));     // everything is checked before the long copy
            Directory.CreateDirectory(Path.Combine(folder, "cache")); long start = GameSize + Slack;
            if (!(File.Exists(mark) && File.Exists(dst) && new FileInfo(dst).Length >= start))
            {
                if (File.Exists(mark)) File.Delete(mark);
                using (FileStream o = new FileStream(dst, FileMode.Create, FileAccess.Write, FileShare.None, 1 << 16))
                {
                    byte[] b = new byte[8 << 20]; o.Write(new byte[a.TocLen + Slack], 0, a.TocLen + Slack); a.F.Position = a.TocLen; long left = GameSize - a.TocLen; int last = -1;
                    while (left > 0)
                    {
                        int k = a.F.Read(b, 0, (int)Math.Min(b.Length, left)); if (k <= 0) throw new RusException("Не удалось прочитать game.psarc до конца.");
                        o.Write(b, 0, k); left -= k; int p = (int)(100 - left * 100 / GameSize); if (p != last && progress != null) progress(last = p);
                    }
                    o.Flush(true);
                }
                File.WriteAllText(mark, "ok");
            }
            List<int> z = new List<int>(a.Z.GetRange(0, (a.TocLen - 32 - 30 * a.N) / 2)); byte[] head = new byte[a.TocLen + Slack]; Buffer.BlockCopy(a.Toc, 0, head, 0, 32 + 30 * a.N);
            for (int i = 0; i < a.N; i++) Put(head, 32 + 30 * i + 25, 5, a.Off[i] + Slack);
            using (FileStream o = new FileStream(dst, FileMode.Open, FileAccess.Write, FileShare.None, 1 << 16))
            {
                o.SetLength(start); o.Position = start;
                for (int q = 0; q < files.Count; q++)
                {
                    int i = a.Find(files[q].Name), e = 32 + 30 * i, zi = a.Zi[i]; byte[] d = made[q]; long was = (a.Size[i] + RusArchive.Block - 1) / RusArchive.Block, now = (d.Length + RusArchive.Block - 1) / RusArchive.Block;
                    if (now > was) { zi = z.Count; for (long j = 0; j < now; j++) z.Add(0); }
                    Put(head, e + 16, 4, zi); Put(head, e + 20, 5, d.Length); Put(head, e + 25, 5, o.Position);
                    for (int j = 0; j < now; j++) { byte[] c = Pack(d, j * RusArchive.Block, Math.Min(RusArchive.Block, d.Length - j * RusArchive.Block)); z[zi + j] = c.Length & 0xFFFF; o.Write(c, 0, c.Length); }
                }
                int toc = 32 + 30 * a.N + 2 * z.Count; if (toc > head.Length) throw new RusException("Таблица архива не помещается.");
                Put(head, 12, 4, toc); for (int j = 0; j < z.Count; j++) Put(head, 32 + 30 * a.N + 2 * j, 2, z[j]);
                o.Position = 0; o.Write(head, 0, head.Length); o.Flush(true);
            }
            for (int q = 0; q < files.Count; q++) if (files[q].Cache != "") File.WriteAllBytes(Path.Combine(Path.Combine(folder, "cache"), files[q].Cache), made[q]);
            using (RusArchive c = new RusArchive(dst))                      // read back: every Russian file and a sample of the others
            {
                Dictionary<int, bool> mine = new Dictionary<int, bool>();
                for (int q = 0; q < files.Count; q++) { int i = c.Find(files[q].Name); mine[i] = true; if (!Same(Md5(c.Read(i)), files[q].DstMd5)) throw new RusException("Проверка не прошла: " + files[q].Name); }
                for (int i = 1; i < a.N; i += 20) if (!mine.ContainsKey(i) && a.Size[i] < 40 << 20 && !Same(a.Read(i), c.Read(i))) throw new RusException("Копия архива не совпала с оригиналом: " + a.Names[i]);
            }
        }
        return files.Count;
    }

    // If the game ever copied a Russian file into its own cache, the original is taken from the game's archive again. Returns the number of files.
    public static int CleanCache(string game, string bin, string cache)
    {
        List<RusFile> files = Load(bin); int n = 0; if (!Directory.Exists(cache)) return 0;
        using (RusArchive a = OpenGame(game))
            foreach (RusFile f in files)
            {
                string p = f.Cache == "" || Same(f.SrcMd5, f.DstMd5) ? null : Path.Combine(cache, f.Cache);
                if (p != null && File.Exists(p) && Same(Md5(File.ReadAllBytes(p)), f.DstMd5)) { File.WriteAllBytes(p, Original(a, f)); n++; }
            }
        return n;
    }
}
