using System;
using System.Collections.Generic;

namespace LumaDeckApp
{
    internal static class MccsCapabilitiesParser
    {
        internal static IList<int> ParseInputSourceValues(
            string capabilities)
        {
            try
            {
                if (string.IsNullOrWhiteSpace(capabilities) ||
                    !HasBalancedParentheses(capabilities))
                {
                    return ReadOnlyCopy(null);
                }

                for (var index = 0;
                    index <= capabilities.Length - 3;
                    index += 1)
                {
                    if (!MatchesVcp(capabilities, index))
                    {
                        continue;
                    }

                    var open = index + 3;
                    SkipWhitespace(capabilities, ref open);
                    if (open >= capabilities.Length ||
                        capabilities[open] != '(')
                    {
                        continue;
                    }

                    var close = FindMatchingClose(
                        capabilities, open);
                    if (close < 0)
                    {
                        return ReadOnlyCopy(null);
                    }

                    IList<int> values;
                    bool foundFeature;
                    if (!TryParseVcpBlock(
                        capabilities,
                        open + 1,
                        close,
                        out foundFeature,
                        out values))
                    {
                        return ReadOnlyCopy(null);
                    }

                    if (foundFeature)
                    {
                        return ReadOnlyCopy(values);
                    }

                    index = close;
                }
            }
            catch
            {
                return ReadOnlyCopy(null);
            }

            return ReadOnlyCopy(null);
        }

        private static bool TryParseVcpBlock(
            string text,
            int start,
            int end,
            out bool foundFeature,
            out IList<int> values)
        {
            foundFeature = false;
            values = null;
            var parsedFeature = false;
            IList<int> parsedValues = null;
            var index = start;
            while (index < end)
            {
                SkipWhitespace(text, ref index);
                if (index >= end)
                {
                    break;
                }

                var tokenStart = index;
                while (index < end && IsHexDigit(text[index]))
                {
                    index += 1;
                }

                if (tokenStart == index)
                {
                    return false;
                }

                var tokenLength = index - tokenStart;
                SkipWhitespace(text, ref index);
                if (index < end && text[index] == '(')
                {
                    var close = FindMatchingClose(text, index);
                    if (close < 0 || close > end)
                    {
                        return false;
                    }

                    if (tokenLength == 2 &&
                        text[tokenStart] == '6' &&
                        text[tokenStart + 1] == '0')
                    {
                        IList<int> parsed;
                        if (!TryParseValues(
                            text,
                            index + 1,
                            close,
                            out parsed))
                        {
                            return false;
                        }

                        if (!parsedFeature)
                        {
                            parsedFeature = true;
                            parsedValues = parsed;
                        }
                    }

                    index = close + 1;
                }
                else if (index < end && !IsHexDigit(text[index]))
                {
                    return false;
                }
            }

            foundFeature = parsedFeature;
            values = parsedValues;
            return true;
        }

        private static bool TryParseValues(
            string text,
            int start,
            int end,
            out IList<int> values)
        {
            var parsed = new List<int>();
            var seen = new HashSet<int>();
            var index = start;
            while (index < end)
            {
                SkipWhitespace(text, ref index);
                if (index >= end)
                {
                    break;
                }

                var tokenStart = index;
                while (index < end && IsHexDigit(text[index]))
                {
                    index += 1;
                }

                var tokenLength = index - tokenStart;
                if (tokenLength == 0 ||
                    (tokenLength > 2 && tokenLength % 2 != 0))
                {
                    values = null;
                    return false;
                }

                var pairLength = tokenLength <= 2
                    ? tokenLength
                    : 2;
                for (var offset = 0;
                    offset < tokenLength;
                    offset += pairLength)
                {
                    var value = 0;
                    for (var digit = 0;
                        digit < pairLength;
                        digit += 1)
                    {
                        value =
                            (value << 4) +
                            HexValue(text[
                                tokenStart +
                                offset +
                                digit]);
                    }

                    if (seen.Add(value))
                    {
                        parsed.Add(value);
                    }
                }

                if (index < end && !char.IsWhiteSpace(text[index]))
                {
                    values = null;
                    return false;
                }
            }

            values = parsed;
            return true;
        }

        private static bool MatchesVcp(string text, int index)
        {
            if (!CharsEqualIgnoreCase(text[index], 'v') ||
                !CharsEqualIgnoreCase(text[index + 1], 'c') ||
                !CharsEqualIgnoreCase(text[index + 2], 'p'))
            {
                return false;
            }

            if (index > 0 &&
                char.IsLetterOrDigit(text[index - 1]))
            {
                return false;
            }

            var after = index + 3;
            return after >= text.Length ||
                !char.IsLetterOrDigit(text[after]);
        }

        private static bool HasBalancedParentheses(string text)
        {
            var depth = 0;
            for (var index = 0; index < text.Length; index += 1)
            {
                if (text[index] == '(')
                {
                    depth += 1;
                }
                else if (text[index] == ')')
                {
                    depth -= 1;
                    if (depth < 0)
                    {
                        return false;
                    }
                }
            }

            return depth == 0;
        }

        private static int FindMatchingClose(
            string text,
            int open)
        {
            var depth = 0;
            for (var index = open;
                index < text.Length;
                index += 1)
            {
                if (text[index] == '(')
                {
                    depth += 1;
                }
                else if (text[index] == ')')
                {
                    depth -= 1;
                    if (depth == 0)
                    {
                        return index;
                    }
                }
            }

            return -1;
        }

        private static void SkipWhitespace(
            string text,
            ref int index)
        {
            while (index < text.Length &&
                char.IsWhiteSpace(text[index]))
            {
                index += 1;
            }
        }

        private static bool IsHexDigit(char value)
        {
            return (value >= '0' && value <= '9') ||
                (value >= 'a' && value <= 'f') ||
                (value >= 'A' && value <= 'F');
        }

        private static int HexValue(char value)
        {
            if (value >= '0' && value <= '9')
            {
                return value - '0';
            }

            if (value >= 'a' && value <= 'f')
            {
                return value - 'a' + 10;
            }

            return value - 'A' + 10;
        }

        private static bool CharsEqualIgnoreCase(
            char left,
            char right)
        {
            return char.ToUpperInvariant(left) ==
                char.ToUpperInvariant(right);
        }

        private static IList<int> ReadOnlyCopy(
            IEnumerable<int> values)
        {
            var copy = values == null
                ? new List<int>()
                : new List<int>(values);
            return copy.AsReadOnly();
        }
    }
}
