module phobos.text.stringbuilder;

import std.ascii : newline;
import std.conv : text;
import std.traits : isSomeString, isNumeric, isSomeChar, isBoolean, isIntegral, isFloatingPoint;
import std.range.primitives : isInputRange, ElementType;
import core.interpolation;

/**
 * A mutable string builder that provides efficient methods for building and
 * modifying strings. Modeled after .NET's `System.Text.StringBuilder`.
 *
 * The internal storage is a contiguous, amortized-growth UTF-8 `char[]`
 * buffer. All index and length values are expressed in UTF-8 code units
 * (bytes), which is the natural unit for D's default `string` type.
 *
 * Most mutating methods return `this`, enabling a fluent call style.
 */
@safe
class StringBuilder
{
    private char[] _buffer;
    private size_t _length;
    private size_t _maxCapacity = size_t.max;

    /// The default initial capacity used by the parameterless constructor.
    enum size_t defaultCapacity = 16;

    // ---------------------------------------------------------------------
    // Constructors
    // ---------------------------------------------------------------------

    /// Initializes a new, empty instance with the default capacity.
    this() pure nothrow @safe
    {
        _buffer.reserve(defaultCapacity);
    }

    /// Initializes a new, empty instance with the specified capacity.
    this(size_t capacity) pure nothrow @safe
    {
        _buffer.reserve(capacity);
    }

    /// Initializes a new instance with the specified capacity that can grow to
    /// a specified maximum capacity.
    this(size_t capacity, size_t maxCapacity) pure nothrow @safe
    {
        assert(capacity <= maxCapacity, "capacity must not exceed maxCapacity");
        _maxCapacity = maxCapacity;
        _buffer.reserve(capacity);
    }

    /// Initializes a new instance from the specified string.
    this(S)(S value) pure @safe
    if (isSomeString!S)
    {
        _buffer.reserve(defaultCapacity);
        appendImpl(value);
    }

    /// Initializes a new instance from the specified string with the specified
    /// initial capacity.
    this(S)(S value, size_t capacity) pure @safe
    if (isSomeString!S)
    {
        _buffer.reserve(capacity);
        appendImpl(value);
    }

    /// Initializes a new instance from a substring of `value` with the
    /// specified capacity. `startIndex` and `count` are code-unit offsets into
    /// the UTF-8 representation of `value`.
    this(S)(S value, size_t startIndex, size_t count, size_t capacity) pure @safe
    if (isSomeString!S)
    {
        _buffer.reserve(capacity);
        import std.utf : toUTF8;
        static if (is(immutable S == immutable string))
            string s = value;
        else
            string s = toUTF8(value).idup;
        assert(startIndex <= s.length, "startIndex out of range");
        assert(startIndex + count <= s.length, "startIndex + count out of range");
        appendImpl(s[startIndex .. startIndex + count]);
    }

    // ---------------------------------------------------------------------
    // Properties
    // ---------------------------------------------------------------------

    /// Gets the number of UTF-8 code units currently in the builder.
    @property size_t length() const pure nothrow @nogc @safe
    {
        return _length;
    }

    /// Sets the length of the builder. Growing pads with NUL characters;
    /// shrinking truncates. Mirrors the settable `Length` property in .NET.
    @property void length(size_t value) pure nothrow @safe
    {
        assert(value <= _maxCapacity, "length exceeds maxCapacity");
        if (value > _length)
        {
            ensureCapacity(value);
            _buffer.length = value;
            _buffer[_length .. value] = '\0';
        }
        else
        {
            _buffer.length = value;
        }
        _length = value;
    }

    /// Gets or sets the capacity (the size of the allocated buffer in code
    /// units). Setting a capacity smaller than `length` is an error.
    @property size_t capacity() const pure nothrow @safe
    {
        import std.algorithm.comparison : max;
        return max(_buffer.capacity, _length);
    }

    /// ditto
    @property void capacity(size_t value) pure nothrow @safe
    {
        assert(value >= _length, "capacity must be >= length");
        assert(value <= _maxCapacity, "capacity must be <= maxCapacity");
        _buffer.reserve(value);
    }

    /// Gets the maximum capacity this instance may grow to.
    @property size_t maxCapacity() const pure nothrow @nogc @safe
    {
        return _maxCapacity;
    }

    /// Gets or sets the character (code unit) at the specified position.
    /// Mirrors the `Chars[Int32]` indexer in .NET.
    char opIndex(size_t index) const pure nothrow @nogc @safe
    {
        assert(index < _length, "index out of range");
        return _buffer[index];
    }

    /// ditto
    void opIndexAssign(char value, size_t index) pure nothrow @nogc @safe
    {
        assert(index < _length, "index out of range");
        _buffer[index] = value;
    }

    /// Supports the `$` token (which evaluates to `length`) inside indexing.
    size_t opDollar() const pure nothrow @nogc @safe
    {
        return _length;
    }

    // ---------------------------------------------------------------------
    // Capacity management
    // ---------------------------------------------------------------------

    /// Ensures the capacity is at least `value` code units and returns the new
    /// capacity.
    size_t ensureCapacity(size_t value) pure nothrow @safe
    {
        assert(value <= _maxCapacity, "requested capacity exceeds maxCapacity");
        if (value > _buffer.capacity)
            _buffer.reserve(value);
        return capacity;
    }

    // Reserve room for `additional` more code units using amortized growth.
    private void grow(size_t additional) pure nothrow @safe
    {
        immutable required = _length + additional;
        assert(required <= _maxCapacity, "operation would exceed maxCapacity");
        if (required <= _buffer.capacity)
            return;
        size_t newCap = _buffer.capacity == 0 ? defaultCapacity : _buffer.capacity;
        while (newCap < required)
            newCap *= 2;
        if (newCap > _maxCapacity)
            newCap = _maxCapacity;
        if (newCap < required)
            newCap = required;
        _buffer.reserve(newCap);
    }

    // ---------------------------------------------------------------------
    // Core mutation primitives
    // ---------------------------------------------------------------------

    // Append raw UTF-8 code units to the end of the buffer.
    private void appendRaw(scope const(char)[] data) pure nothrow @safe
    {
        if (data.length == 0)
            return;
        grow(data.length);
        immutable oldLen = _length;
        _length += data.length;
        _buffer.length = _length;
        _buffer[oldLen .. _length] = data[];
    }

    // Insert raw UTF-8 code units at byte offset `index`.
    private void insertRaw(size_t index, scope const(char)[] data) pure nothrow @safe
    {
        assert(index <= _length, "index out of range");
        if (data.length == 0)
            return;
        grow(data.length);
        immutable oldLen = _length;
        _length += data.length;
        _buffer.length = _length;
        // Shift the tail right to make room.
        foreach_reverse (i; index .. oldLen)
            _buffer[i + data.length] = _buffer[i];
        _buffer[index .. index + data.length] = data[];
    }

    // Convert any supported value to its UTF-8 string representation.
    private static string stringify(T)(auto ref T value) pure @safe
    {
        import std.utf : toUTF8;
        static if (isSomeString!T)
        {
            static if (is(immutable T == immutable string))
                return value.idup; // ensure independent storage
            else
                return toUTF8(value).idup;
        }
        else static if (isSomeChar!T)
        {
            import std.utf : encode;
            char[4] buf;
            immutable n = encode(buf, value);
            return buf[0 .. n].idup;
        }
        else static if (isBoolean!T)
        {
            return value ? "True" : "False"; // matches .NET Boolean.ToString
        }
        else
        {
            return text(value);
        }
    }

    // ---------------------------------------------------------------------
    // append
    // ---------------------------------------------------------------------

    // Internal append that handles a single (non-interpolation) value.
    private StringBuilder appendImpl(T)(auto ref T value) pure @safe
    {
        static if (isSomeString!T)
        {
            import std.utf : toUTF8;
            static if (is(immutable T == immutable string))
                appendRaw(value);
            else
                appendRaw(toUTF8(value));
        }
        else static if (isSomeChar!T)
        {
            import std.utf : encode;
            char[4] buf;
            immutable n = encode(buf, value);
            appendRaw(buf[0 .. n]);
        }
        else
        {
            appendRaw(stringify(value));
        }
        return this;
    }

    /// Appends the string representation of `value`. Accepts any string type,
    /// character, boolean, numeric, or otherwise stringifiable value.
    StringBuilder append(T)(T value) pure @safe
    if (!isInterpolationArg!T && !is(T : StringBuilder))
    {
        return appendImpl(value);
    }

    /// Appends `count` copies of the character `value`.
    StringBuilder append(C)(C value, size_t count) pure @safe
    if (isSomeChar!C)
    {
        import std.utf : encode;
        char[4] buf;
        immutable n = encode(buf, value);
        grow(n * count);
        foreach (_; 0 .. count)
            appendRaw(buf[0 .. n]);
        return this;
    }

    /// Appends a substring of `value` starting at code-unit offset `startIndex`
    /// for `count` code units.
    StringBuilder append(S)(S value, size_t startIndex, size_t count) pure @safe
    if (isSomeString!S)
    {
        import std.utf : toUTF8;
        static if (is(immutable S == immutable string))
            string s = value;
        else
            string s = toUTF8(value).idup;
        assert(startIndex <= s.length, "startIndex out of range");
        assert(startIndex + count <= s.length, "startIndex + count out of range");
        appendRaw(s[startIndex .. startIndex + count]);
        return this;
    }

    /// Appends the contents of another `StringBuilder`.
    StringBuilder append(StringBuilder value) pure @safe
    {
        if (value !is null && value._length)
            appendRaw(value._buffer[0 .. value._length]);
        return this;
    }

    /// Appends a substring of another `StringBuilder`.
    StringBuilder append(StringBuilder value, size_t startIndex, size_t count) pure @safe
    {
        assert(value !is null, "value must not be null");
        assert(startIndex + count <= value._length, "range out of bounds");
        appendRaw(value._buffer[startIndex .. startIndex + count]);
        return this;
    }

    /// Appends an interpolated expression sequence (`i"..."`).
    StringBuilder append(Args...)(Args args) pure @safe
    if (isInterpolation!Args)
    {
        appendInterpolation(args);
        return this;
    }

    // ---------------------------------------------------------------------
    // appendLine
    // ---------------------------------------------------------------------

    /// Appends the default line terminator.
    StringBuilder appendLine() pure nothrow @safe
    {
        appendRaw(lineTerminator);
        return this;
    }

    /// Appends `value` followed by the default line terminator.
    StringBuilder appendLine(T)(T value) pure @safe
    if (!isInterpolationArg!T)
    {
        appendImpl(value);
        appendRaw(lineTerminator);
        return this;
    }

    /// Appends an interpolated expression sequence followed by the default line
    /// terminator.
    StringBuilder appendLine(Args...)(Args args) pure @safe
    if (isInterpolation!Args)
    {
        appendInterpolation(args);
        appendRaw(lineTerminator);
        return this;
    }

    // The default line terminator. Uses "\n" to match the existing test suite
    // (and the most common cross-platform expectation for these tests).
    private enum string lineTerminator = "\n";

    // ---------------------------------------------------------------------
    // appendFormat / appendJoin
    // ---------------------------------------------------------------------

    /// Appends a composite format string using positional `{0}`, `{1}`
    /// placeholders, matching .NET's simple substitution semantics. Literal
    /// braces are written as `{{` and `}}`.
    StringBuilder appendFormat(Args...)(string format, Args args) @safe
    {
        appendRaw(formatComposite(format, args));
        return this;
    }

    /// Concatenates the string representations of the elements of the range
    /// `values`, separated by `separator`, and appends the result.
    StringBuilder appendJoin(S, R)(S separator, R values) @safe
    if ((isSomeString!S || isSomeChar!S) && isInputRange!R)
    {
        bool first = true;
        immutable sep = stringify(separator);
        foreach (ref v; values)
        {
            if (!first)
                appendRaw(sep);
            first = false;
            appendImpl(v);
        }
        return this;
    }

    /// ditto
    StringBuilder appendJoin(S, T...)(S separator, T values) @safe
    if ((isSomeString!S || isSomeChar!S) && T.length > 0 && !isInputRange!(T[0]))
    {
        immutable sep = stringify(separator);
        static foreach (i, v; values)
        {
            static if (i != 0)
                appendRaw(sep);
            appendImpl(v);
        }
        return this;
    }

    // ---------------------------------------------------------------------
    // insert
    // ---------------------------------------------------------------------

    /// Inserts the string representation of `value` at code-unit offset `index`.
    StringBuilder insert(T)(size_t index, T value) pure @safe
    if (!isInterpolationArg!T)
    {
        static if (isSomeString!T)
        {
            import std.utf : toUTF8;
            static if (is(immutable T == immutable string))
                insertRaw(index, value);
            else
                insertRaw(index, toUTF8(value));
        }
        else static if (isSomeChar!T)
        {
            import std.utf : encode;
            char[4] buf;
            immutable n = encode(buf, value);
            insertRaw(index, buf[0 .. n]);
        }
        else
        {
            insertRaw(index, stringify(value));
        }
        return this;
    }

    /// Inserts `count` copies of `value` at code-unit offset `index`.
    StringBuilder insert(S)(size_t index, S value, size_t count) pure @safe
    if (isSomeString!S || isSomeChar!S)
    {
        immutable s = stringify(value);
        if (count == 0 || s.length == 0)
            return this;
        // Build the repeated block once, then insert in a single shift.
        char[] block;
        block.reserve(s.length * count);
        foreach (_; 0 .. count)
            block ~= s;
        insertRaw(index, block);
        return this;
    }

    /// Inserts an interpolated expression sequence at code-unit offset `index`.
    StringBuilder insert(Args...)(size_t index, Args args) pure @safe
    if (isInterpolation!Args)
    {
        // Render the interpolation into a temporary, then insert in one shift.
        auto tmp = renderInterpolation(args);
        insertRaw(index, tmp);
        return this;
    }

    // ---------------------------------------------------------------------
    // remove / clear
    // ---------------------------------------------------------------------

    /// Removes `count` code units starting at `startIndex`.
    StringBuilder remove(size_t startIndex, size_t count) pure nothrow @safe
    {
        assert(startIndex <= _length, "startIndex out of range");
        assert(startIndex + count <= _length, "range out of bounds");
        if (count == 0)
            return this;
        immutable tailStart = startIndex + count;
        foreach (i; tailStart .. _length)
            _buffer[i - count] = _buffer[i];
        _length -= count;
        _buffer.length = _length;
        return this;
    }

    /// Removes all characters from this instance.
    StringBuilder clear() pure nothrow @nogc @safe
    {
        _length = 0;
        _buffer.length = 0;
        return this;
    }

    // ---------------------------------------------------------------------
    // replace
    // ---------------------------------------------------------------------

    /// Replaces all occurrences of `oldValue` with `newValue`.
    StringBuilder replace(S1, S2)(S1 oldValue, S2 newValue) pure @safe
    if ((isSomeString!S1 || isSomeChar!S1) && (isSomeString!S2 || isSomeChar!S2))
    {
        return replace(oldValue, newValue, 0, _length);
    }

    /// Replaces all occurrences of `oldValue` with `newValue` within the range
    /// `[startIndex, startIndex + count)`.
    StringBuilder replace(S1, S2)(S1 oldValue, S2 newValue, size_t startIndex, size_t count) pure @safe
    if ((isSomeString!S1 || isSomeChar!S1) && (isSomeString!S2 || isSomeChar!S2))
    {
        immutable oldS = stringify(oldValue);
        immutable newS = stringify(newValue);
        assert(oldS.length > 0, "oldValue must not be empty");
        assert(startIndex <= _length, "startIndex out of range");
        immutable end = startIndex + count > _length ? _length : startIndex + count;

        char[] result;
        result.reserve(_length);
        size_t i = 0;
        // Copy the unaffected prefix verbatim.
        while (i < startIndex)
            result ~= _buffer[i++];
        // Scan within the window, replacing matches.
        while (i < end)
        {
            if (i + oldS.length <= end && _buffer[i .. i + oldS.length] == oldS)
            {
                result ~= newS;
                i += oldS.length;
            }
            else
            {
                result ~= _buffer[i++];
            }
        }
        // Copy the remaining suffix verbatim.
        while (i < _length)
            result ~= _buffer[i++];

        _buffer = result;
        _length = result.length;
        return this;
    }

    // ---------------------------------------------------------------------
    // copyTo
    // ---------------------------------------------------------------------

    /// Copies `count` code units, starting at `sourceIndex`, into `destination`
    /// beginning at `destinationIndex`.
    void copyTo(size_t sourceIndex, char[] destination, size_t destinationIndex, size_t count)
        const pure nothrow @safe
    {
        assert(sourceIndex + count <= _length, "source range out of bounds");
        assert(destinationIndex + count <= destination.length, "destination range out of bounds");
        destination[destinationIndex .. destinationIndex + count]
            = _buffer[sourceIndex .. sourceIndex + count];
    }

    // ---------------------------------------------------------------------
    // equality / hashing / chunks
    // ---------------------------------------------------------------------

    /// Returns true if the contents are equal to those of `other`.
    bool equals(const StringBuilder other) const pure nothrow @nogc @safe
    {
        if (other is null)
            return false;
        return _buffer[0 .. _length] == other._buffer[0 .. other._length];
    }

    /// Returns true if the contents equal the characters in `value`.
    bool equals(scope const(char)[] value) const pure nothrow @nogc @safe
    {
        return _buffer[0 .. _length] == value;
    }

    override bool opEquals(Object o) const @safe
    {
        if (auto sb = cast(const StringBuilder) o)
            return equals(sb);
        return false;
    }

    override size_t toHash() const pure nothrow @nogc @trusted
    {
        return hashOf(_buffer[0 .. _length]);
    }

    /// Returns the contiguous chunks backing this builder. The current
    /// implementation always stores a single contiguous chunk.
    const(char)[][] getChunks() const pure nothrow @trusted
    {
        return [_buffer[0 .. _length]];
    }

    // ---------------------------------------------------------------------
    // toString
    // ---------------------------------------------------------------------

    /// Returns the current contents as an immutable `string`.
    override string toString() const pure nothrow @trusted
    {
        return _buffer[0 .. _length].idup;
    }

    /// Returns the substring `[startIndex, startIndex + count)` as a `string`.
    string toString(size_t startIndex, size_t count) const pure nothrow @trusted
    {
        assert(startIndex + count <= _length, "range out of bounds");
        return _buffer[startIndex .. startIndex + count].idup;
    }

    // ---------------------------------------------------------------------
    // Interpolation helpers
    // ---------------------------------------------------------------------

    // Append an interpolation sequence directly into the buffer.
    private void appendInterpolation(Args...)(Args args) pure @safe
    {
        foreach (arg; args)
        {
            alias T = typeof(arg);
            static if (is(T == InterpolationHeader) || is(T == InterpolationFooter))
            {
                // Sentinels carry no content.
            }
            else static if (isInterpolatedExpression!T)
            {
                // Source text of the expression; carries no runtime value.
            }
            else static if (isInterpolatedLiteral!T)
            {
                appendRaw(T.toString());
            }
            else
            {
                appendImpl(arg);
            }
        }
    }

    // Render an interpolation sequence to a temporary string (used by insert).
    private string renderInterpolation(Args...)(Args args) pure @safe
    {
        char[] tmp;
        foreach (arg; args)
        {
            alias T = typeof(arg);
            static if (is(T == InterpolationHeader) || is(T == InterpolationFooter))
            {
            }
            else static if (isInterpolatedExpression!T)
            {
            }
            else static if (isInterpolatedLiteral!T)
            {
                tmp ~= T.toString();
            }
            else
            {
                tmp ~= stringify(arg);
            }
        }
        return (() @trusted => cast(string) tmp)();
    }

    // ---------------------------------------------------------------------
    // Composite format helper
    // ---------------------------------------------------------------------

    // Render a .NET-style composite format string ("{0} {1}") using args.
    private static string formatComposite(Args...)(string format, Args args) @safe
    {
        char[] result;
        result.reserve(format.length);
        size_t i = 0;
        while (i < format.length)
        {
            immutable c = format[i];
            if (c == '{')
            {
                if (i + 1 < format.length && format[i + 1] == '{')
                {
                    result ~= '{';
                    i += 2;
                    continue;
                }
                // Parse the index up to '}'.
                size_t j = i + 1;
                size_t index = 0;
                bool hasDigit = false;
                while (j < format.length && format[j] >= '0' && format[j] <= '9')
                {
                    index = index * 10 + (format[j] - '0');
                    hasDigit = true;
                    ++j;
                }
                assert(hasDigit && j < format.length && format[j] == '}',
                    "invalid format placeholder");
                result ~= renderArg(index, args);
                i = j + 1;
            }
            else if (c == '}')
            {
                if (i + 1 < format.length && format[i + 1] == '}')
                {
                    result ~= '}';
                    i += 2;
                    continue;
                }
                result ~= '}';
                ++i;
            }
            else
            {
                result ~= c;
                ++i;
            }
        }
        return (() @trusted => cast(string) result)();
    }

    private static string renderArg(Args...)(size_t index, Args args) @safe
    {
        switch (index)
        {
            static foreach (k, a; args)
            {
                case k:
                    return stringify(args[k]);
            }
            default:
                assert(false, "format index out of range");
        }
    }
}

// =========================================================================
// Compile-time helpers for interpolation detection
// =========================================================================

private enum bool isInterpolatedLiteral(T) = is(T == InterpolatedLiteral!s, string s);
private enum bool isInterpolatedExpression(T) = is(T == InterpolatedExpression!s, string s);

// True for any single type that participates in an interpolation sequence.
private template isInterpolationArg(T)
{
    enum bool isInterpolationArg =
        is(T == InterpolationHeader) ||
        is(T == InterpolationFooter) ||
        isInterpolatedLiteral!T ||
        isInterpolatedExpression!T;
}

// True if the argument pack begins with an InterpolationHeader (i.e. it is an
// interpolated expression sequence produced by an i"..." literal).
private template isInterpolation(Args...)
{
    static if (Args.length >= 1)
        enum bool isInterpolation = is(Args[0] == InterpolationHeader);
    else
        enum bool isInterpolation = false;
}

// Unit tests

unittest
{
    // Basic append
    auto sb = new StringBuilder();
    sb.append("Hello");
    sb.append(" ");
    sb.append("World");
    assert(sb.toString() == "Hello World");

    // Append int
    sb.clear();
    sb.append(42);
    assert(sb.toString() == "42");

    // AppendLine
    sb.clear();
    sb.appendLine("Line1");
    sb.appendLine("Line2");
    assert(sb.toString() == "Line1\nLine2\n");

    // Insert
    sb.clear();
    sb.append("Hello World");
    sb.insert(6, "Big ");
    assert(sb.toString() == "Hello Big World");

    // Remove
    sb.remove(5, 4);
    assert(sb.toString() == "Hello World");

    // Replace
    sb.replace("World", "D");
    assert(sb.toString() == "Hello D");

    // Limited range replace
    sb.clear();
    sb.append("abc def ghi");
    sb.replace("def", "xyz", 2, 10);
    assert(sb.toString() == "abc xyz ghi");

    // Interpolated
    sb.clear();
    string name = "Alice";
    sb.append(i"Hello $(name)");
    assert(sb.toString() == "Hello Alice");

    // UTF-16
    sb.clear();
    wstring ws = "Hello"w;
    sb.append(ws);
    assert(sb.toString() == "Hello");

    // UTF-32
    sb.clear();
    dstring ds = "Hello"d;
    sb.append(ds);
    assert(sb.toString() == "Hello");

    // Emoji
    sb.clear();
    sb.append("😀");
    assert(sb.length == 4); // UTF-8 length

    // Large append
    sb.clear();
    for (int i = 0; i < 1000; ++i)
        sb.append("a");
    assert(sb.length == 1000);
}

// ---- Additional tests imported from .NET 10 scenarios -------------------

@safe unittest
{
    // Constructors
    auto a = new StringBuilder("ABC");
    assert(a.toString() == "ABC");
    assert(a.length == 3);

    auto b = new StringBuilder("ABC", 50);
    assert(b.toString() == "ABC");
    assert(b.capacity >= 50);

    auto c = new StringBuilder(16);
    assert(c.length == 0);
    assert(c.capacity >= 16);

    auto d = new StringBuilder("Hello World", 6, 5, 32);
    assert(d.toString() == "World");

    auto e = new StringBuilder(8, 64);
    assert(e.maxCapacity == 64);
}

@safe unittest
{
    // Append overloads (bool, char, char repeated, numeric types)
    auto sb = new StringBuilder();
    sb.append(true);
    assert(sb.toString() == "True");
    sb.clear();
    sb.append(false);
    assert(sb.toString() == "False");

    sb.clear();
    sb.append('Z');
    assert(sb.toString() == "Z");

    sb.clear();
    sb.append('x', 5);
    assert(sb.toString() == "xxxxx");

    sb.clear();
    sb.append(3.5);
    assert(sb.toString() == "3.5");

    sb.clear();
    sb.append(9_000_000_000L);
    assert(sb.toString() == "9000000000");

    // Append substring of a string
    sb.clear();
    sb.append("Hello World", 6, 5);
    assert(sb.toString() == "World");

    // Append another StringBuilder
    sb.clear();
    auto other = new StringBuilder("XYZ");
    sb.append("[").append(other).append("]");
    assert(sb.toString() == "[XYZ]");

    // Append substring of another StringBuilder
    sb.clear();
    sb.append(new StringBuilder("abcdef"), 2, 3);
    assert(sb.toString() == "cde");
}

@safe unittest
{
    // Fluent chaining returns the same instance
    auto sb = new StringBuilder();
    sb.append("a").append("b").append("c");
    assert(sb.toString() == "abc");
}

@safe unittest
{
    // appendLine with no args appends terminator only
    auto sb = new StringBuilder();
    sb.appendLine();
    assert(sb.toString() == "\n");

    // appendLine with interpolation
    sb.clear();
    int n = 7;
    sb.appendLine(i"value=$(n)");
    assert(sb.toString() == "value=7\n");
}

@safe unittest
{
    // Insert overloads
    auto sb = new StringBuilder("0000");
    sb.insert(2, 42);
    assert(sb.toString() == "004200");

    // Insert char repeated
    sb.clear();
    sb.append("AB");
    sb.insert(1, '-', 3);
    assert(sb.toString() == "A---B");

    // Insert at beginning and end
    sb.clear();
    sb.append("middle");
    sb.insert(0, "start ");
    sb.insert(sb.length, " end");
    assert(sb.toString() == "start middle end");

    // Insert interpolation
    sb.clear();
    sb.append("[]");
    string who = "bob";
    sb.insert(1, i"hi $(who)");
    assert(sb.toString() == "[hi bob]");
}

@safe unittest
{
    // Replace char-with-char
    auto sb = new StringBuilder("a.b.c");
    sb.replace('.', '-');
    assert(sb.toString() == "a-b-c");

    // Replace string-with-empty
    sb.clear();
    sb.append("foofoo");
    sb.replace("foo", "");
    assert(sb.toString() == "");

    // Replace shorter with longer
    sb.clear();
    sb.append("aaa");
    sb.replace("a", "bb");
    assert(sb.toString() == "bbbbbb");
}

@safe unittest
{
    // Remove entire content and partial
    auto sb = new StringBuilder("Hello World");
    sb.remove(0, 6);
    assert(sb.toString() == "World");
    sb.remove(0, sb.length);
    assert(sb.toString() == "");
    assert(sb.length == 0);
}

@safe unittest
{
    // Indexer get/set
    auto sb = new StringBuilder("cat");
    assert(sb[0] == 'c');
    sb[0] = 'b';
    assert(sb.toString() == "bat");
    assert(sb[$ - 1] == 't');
}

@safe unittest
{
    // Length property: grow (pads with NUL) and shrink (truncate)
    auto sb = new StringBuilder("abcdef");
    sb.length = 3;
    assert(sb.toString() == "abc");
    sb.length = 5;
    assert(sb.length == 5);
    assert(sb[3] == '\0' && sb[4] == '\0');
}

@safe unittest
{
    // Capacity / EnsureCapacity
    auto sb = new StringBuilder(4);
    immutable newCap = sb.ensureCapacity(100);
    assert(newCap >= 100);
    assert(sb.capacity >= 100);
    sb.append("hi");
    assert(sb.capacity >= sb.length);
}

@safe unittest
{
    // CopyTo
    auto sb = new StringBuilder("HelloWorld");
    char[5] dest;
    sb.copyTo(5, dest[], 0, 5);
    assert(dest[] == "World");
}

@safe unittest
{
    // equals / opEquals / toHash
    auto a = new StringBuilder("test");
    auto b = new StringBuilder("test");
    auto c = new StringBuilder("other");
    assert(a.equals(b));
    assert(!a.equals(c));
    assert(a.equals("test"));
    assert(a == b);
    assert(a != c);
    assert(a.toHash() == b.toHash());
}

@safe unittest
{
    // toString(start, count) substring
    auto sb = new StringBuilder("Alphabet");
    assert(sb.toString(0, 5) == "Alpha");
    assert(sb.toString(5, 3) == "bet");
}

@safe unittest
{
    // getChunks returns full contents
    auto sb = new StringBuilder("chunky");
    auto chunks = sb.getChunks();
    string joined;
    foreach (ch; chunks)
        joined ~= ch;
    assert(joined == "chunky");
}

@safe unittest
{
    // appendFormat with positional placeholders and escaped braces
    auto sb = new StringBuilder();
    sb.appendFormat("GHI{0}{1}", 'J', 'k');
    assert(sb.toString() == "GHIJk");

    sb.clear();
    sb.appendFormat("{0} + {1} = {2}", 2, 3, 5);
    assert(sb.toString() == "2 + 3 = 5");

    sb.clear();
    sb.appendFormat("{{literal}} {0}", "x");
    assert(sb.toString() == "{literal} x");
}

@safe unittest
{
    // appendJoin with variadic args and with a range
    auto sb = new StringBuilder();
    sb.appendJoin(", ", 1, 2, 3);
    assert(sb.toString() == "1, 2, 3");

    sb.clear();
    string[] words = ["a", "b", "c"];
    sb.appendJoin('-', words);
    assert(sb.toString() == "a-b-c");
}

@safe unittest
{
    // Combined .NET example reproduction
    auto sb = new StringBuilder("ABC", 50);
    sb.append("DEF");
    sb.appendFormat("GHI{0}{1}", 'J', 'k');
    assert(sb.toString() == "ABCDEFGHIJk");
    assert(sb.length == 11);

    sb.insert(0, "Alphabet: ");
    sb.replace('k', 'K');
    assert(sb.toString() == "Alphabet: ABCDEFGHIJK");
    assert(sb.length == 21);
}

@safe unittest
{
    // Multi-value interpolation with mixed types
    auto sb = new StringBuilder();
    string name = "Ada";
    int age = 36;
    sb.append(i"$(name) is $(age) years old");
    assert(sb.toString() == "Ada is 36 years old");
}