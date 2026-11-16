using System.Net;
using Microsoft.AspNetCore.HttpOverrides;

namespace Sanad.Api;

/// <summary>
/// ممن تُقبل ترويستا X-Forwarded-For وX-Forwarded-Proto. عنوان العميل الذي تبني عليه حدود المعدل (الدخول، OTP) وCAPTCHA
/// يؤخذ من X-Forwarded-For، فلا يُقبل إلا من وسيط معلوم: لو قُبل من أي متصل لزوّر من يصل إلى الخادم مباشرة عنوانه
/// في كل طلب وتجاوز حدود التخمين واستنزاف الرسائل (ADR-0011).
/// <list type="bullet">
/// <item><c>ReverseProxy:KnownProxies</c> عناوين الوسيط، و<c>ReverseProxy:KnownNetworks</c> شبكاته بصيغة CIDR —
/// مصفوفة، أو نص واحد تفصله فواصل (يناسب متغيرات البيئة: <c>ReverseProxy__KnownNetworks=10.0.0.0/8,172.16.0.0/12</c>).</item>
/// <item><c>ReverseProxy:ForwardLimit</c> عدد الوسطاء المتتالين أمام الخادم (1 افتراضياً؛ 2 لـ CDN أمام موزّع حمل).</item>
/// <item><c>ReverseProxy:TrustAllProxies=true</c> إقرار صريح بأن الخادم لا يُوصل إليه إلا عبر الوسيط (شبكة خاصة أو جدار ناري).</item>
/// </list>
/// </summary>
public static class ReverseProxyTrust
{
    private const string Section = "ReverseProxy";
    private static readonly char[] Separators = [',', ';', ' '];

    public static bool IsEnabled(IConfiguration config) => config.GetValue($"{Section}:Enabled", false);

    private static bool TrustsAll(IConfiguration config) => config.GetValue($"{Section}:TrustAllProxies", false);

    private static List<string> Values(IConfiguration config, string key)
    {
        var section = config.GetSection($"{Section}:{key}");
        var raw = section.Value is { Length: > 0 } single
            ? single.Split(Separators, StringSplitOptions.RemoveEmptyEntries)
            : section.GetChildren().Select(c => c.Value ?? string.Empty);
        return raw.Select(v => v.Trim()).Where(v => v.Length > 0).ToList();
    }

    public static void Configure(ForwardedHeadersOptions options, IConfiguration config)
    {
        options.ForwardedHeaders = ForwardedHeaders.XForwardedFor | ForwardedHeaders.XForwardedProto;
        options.ForwardLimit = config.GetValue($"{Section}:ForwardLimit", 1);
        options.KnownIPNetworks.Clear();
        options.KnownProxies.Clear();
        // القائمتان فارغتان = يُقبل من أي متصل؛ لا يكون ذلك إلا بالإقرار الصريح
        if (TrustsAll(config)) return;

        foreach (var proxy in Values(config, "KnownProxies"))
            if (IPAddress.TryParse(proxy, out var address)) options.KnownProxies.Add(address);
        foreach (var network in Values(config, "KnownNetworks"))
            if (System.Net.IPNetwork.TryParse(network, out var parsed)) options.KnownIPNetworks.Add(parsed);

        // لا وسيط معلن (تطوير محلي): الوسيط على الجهاز نفسه فقط، كافتراضي الإطار — لا «أي متصل»
        if (options.KnownProxies.Count == 0 && options.KnownIPNetworks.Count == 0)
        {
            options.KnownProxies.Add(IPAddress.Loopback);
            options.KnownProxies.Add(IPAddress.IPv6Loopback);
        }
    }

    /// <summary>أخطاء الإعداد؛ <paramref name="requireKnownProxy"/> خارج التطوير والاختبار: لا تفعيل بلا وسيط معلوم.</summary>
    public static IEnumerable<string> Problems(IConfiguration config, bool requireKnownProxy)
    {
        if (!IsEnabled(config)) yield break;

        var proxies = Values(config, "KnownProxies");
        var networks = Values(config, "KnownNetworks");
        foreach (var proxy in proxies.Where(p => !IPAddress.TryParse(p, out _)))
            yield return $"ReverseProxy:KnownProxies: «{proxy}» ليس عنوان IP.";
        foreach (var network in networks.Where(n => !System.Net.IPNetwork.TryParse(n, out _)))
            yield return $"ReverseProxy:KnownNetworks: «{network}» ليس شبكة بصيغة CIDR (مثل 10.0.0.0/8).";
        if (config.GetValue($"{Section}:ForwardLimit", 1) is < 1 or > 5)
            yield return "ReverseProxy:ForwardLimit بين 1 و5 (عدد الوسطاء المتتالين أمام الخادم).";
        if (requireKnownProxy && !TrustsAll(config) && proxies.Count == 0 && networks.Count == 0)
            yield return "ReverseProxy:Enabled يتطلب عناوين الوسيط في ReverseProxy:KnownProxies أو شبكته في ReverseProxy:KnownNetworks — " +
                         "أو ReverseProxy:TrustAllProxies=true إن كان الخادم لا يُوصل إليه إلا عبر الوسيط. بدونها يزوّر العميل عنوانه ويتجاوز حدود المعدل.";
    }
}
