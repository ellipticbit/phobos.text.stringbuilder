module phobos.text.stringbuilder;

import std.ascii : newline;
import std.conv : text;
import std.traits : isSomeString;
import core.interpolation;

/**
 * A mutable string builder that provides efficient methods for building and modifying strings.
 * Compatible with .NET's StringBuilder API.
 */
@safe
class StringBuilder
{
    private char[] _buffer;
    private size_t _length;
    private size_t _maxCapacity;

    /**
     * Constructs a new StringBuilder with default capacity.
     */
    this() pure nothrow
    {
        _buffer = new char[](16);
        _maxCapacity = size_t.max;
    }

    /**
     * Constructs a new StringBuilder with the specified capacity.
     */
    this(size_t capacity) pure
    {
        _buffer = new char[](capacity);
        _maxCapacity = size_t.max;
    }

    /**
     * Constructs a new StringBuilder initialized with the given string.
     */
    this(string value) pure
    {
        _buffer = value.dup;
        _length = value.length;
        _maxCapacity = size_t.max;
    }

    /**
     * Constructs a new StringBuilder initialized with the given string and capacity.
     */
    this(string value, size_t capacity) pure
    {
        size_t minCap = value.length > capacity ? value.length : capacity;
        _buffer = new char[](minCap);
        _buffer[0 .. value.length] = value[];
        _length = value.length;
        _maxCapacity = size_t.max;
    }

    /**
     * Constructs a new StringBuilder with substring of value.
     */
    this(string value, size_t startIndex, size_t length, size_t capacity) pure
    {
        size_t minCap = length > capacity ? length : capacity;
        _buffer = new char[](minCap);
        _buffer[0 .. length] = value[startIndex .. startIndex + length];
        _length = length;
        _maxCapacity = size_t.max;
    }

    /**
     * Constructs a new StringBuilder with capacity and maxCapacity.
     */
    this(size_t capacity, size_t maxCapacity) pure
    {
        _buffer = new char[](capacity);
        _maxCapacity = maxCapacity;
    }

    // Properties

    /**
     * Gets or sets the capacity of the StringBuilder.
     */
    @property size_t capacity() const pure nothrow
    {
        return _buffer.length;
    }

    @property void capacity(size_t value) pure
    {
        if (value < _length)
            value = _length;
        if (value > _maxCapacity)
            value = _maxCapacity;
        if (value != _buffer.length)
        {
            _buffer.length = value;
        }
    }

    /**
     * Gets the length of the string in the StringBuilder.
     */
    @property size_t length() const pure nothrow
    {
        return _length;
    }

    /**
     * Gets the maximum capacity of the StringBuilder.
     */
    @property size_t maxCapacity() const pure nothrow
    {
        return _maxCapacity;
    }

    /**
     * Gets or sets the character at the specified index.
     */
    char opIndex(size_t index) const pure
    {
        if (index >= _length)
            throw new Exception("Index out of range");
        return _buffer[index];
    }

    void opIndexAssign(char value, size_t index) pure
    {
        if (index >= _length)
            throw new Exception("Index out of range");
        _buffer[index] = value;
    }

    // Append methods

    StringBuilder append(char value)
    {
        ensureCapacity(_length + 1);
        _buffer[_length] = value;
        _length++;
        return this;
    }

    StringBuilder append(const(char)[] value)
    {
        ensureCapacity(_length + value.length);
        _buffer[_length .. _length + value.length] = value[];
        _length += value.length;
        return this;
    }

    StringBuilder append(string value)
    {
        return append(cast(const(char)[])value);
    }

    StringBuilder append(wstring value)
    {
        import std.utf : toUTF8;
        return append(toUTF8(value));
    }

    StringBuilder append(dstring value)
    {
        import std.utf : toUTF8;
        return append(toUTF8(value));
    }

    StringBuilder append(bool value)
    {
        return append(text(value));
    }

    StringBuilder append(byte value)
    {
        return append(text(value));
    }

    StringBuilder append(ubyte value)
    {
        return append(text(value));
    }

    StringBuilder append(short value)
    {
        return append(text(value));
    }

    StringBuilder append(ushort value)
    {
        return append(text(value));
    }

    StringBuilder append(int value)
    {
        return append(text(value));
    }

    StringBuilder append(uint value)
    {
        return append(text(value));
    }

    StringBuilder append(long value)
    {
        return append(text(value));
    }

    StringBuilder append(ulong value)
    {
        return append(text(value));
    }

    StringBuilder append(float value)
    {
        return append(text(value));
    }

    StringBuilder append(double value)
    {
        return append(text(value));
    }

    StringBuilder append(T)(T value) if (!isSomeString!T && !is(T == char))
    {
        return append(text(value));
    }

    StringBuilder append(string value, size_t startIndex, size_t count)
    {
        if (startIndex + count > value.length)
            throw new Exception("Invalid range");
        return append(value[startIndex .. startIndex + count]);
    }

    StringBuilder append(char value, size_t repeatCount)
    {
        ensureCapacity(_length + repeatCount);
        _buffer[_length .. _length + repeatCount] = value;
        _length += repeatCount;
        return this;
    }

    StringBuilder appendLine()
    {
        return append(newline);
    }

    StringBuilder appendLine(string value)
    {
        append(value);
        return append(newline);
    }

    // InterpolatedExpression
    StringBuilder append(Sequence...)(InterpolationHeader header, Sequence data, InterpolationFooter footer)
    {
        append(header.toString());
        foreach (arg; data) {
            append(text(arg));
        }
        append(footer.toString());
        return this;
    }

    StringBuilder appendLine(Sequence...)(InterpolationHeader header, Sequence data, InterpolationFooter footer)
    {
        append(header.toString());
        foreach (arg; data) {
            append(text(arg));
        }
        append(footer.toString());
        append(newline);
        return this;
    }

    // Insert methods

    StringBuilder insert(size_t index, char value)
    {
        if (index > _length)
            index = _length;
        ensureCapacity(_length + 1);
        shiftRight(index, 1);
        _buffer[index] = value;
        return this;
    }

    StringBuilder insert(size_t index, string value)
    {
        if (index > _length)
            index = _length;
        ensureCapacity(_length + value.length);
        shiftRight(index, value.length);
        _buffer[index .. index + value.length] = value[];
        return this;
    }

    // Add more insert overloads as needed, but for brevity, use template

    StringBuilder insert(T)(size_t index, T value)
    {
        return insert(index, text(value));
    }

    // Remove

    StringBuilder remove(size_t startIndex, size_t length)
    {
        if (startIndex >= _length || length == 0)
            return this;
        if (startIndex + length > _length)
            length = _length - startIndex;
        shiftLeft(startIndex + length, length);
        return this;
    }

    // Replace

    StringBuilder replace(char oldChar, char newChar)
    {
        for (size_t i = 0; i < _length; ++i)
        {
            if (_buffer[i] == oldChar)
                _buffer[i] = newChar;
        }
        return this;
    }

    StringBuilder replace(string oldValue, string newValue)
    {
        // Simple implementation, replace all occurrences
        size_t pos = 0;
        while ((pos = find(_buffer[0 .. _length], oldValue, pos)) != size_t.max)
        {
            size_t oldLen = oldValue.length;
            size_t newLen = newValue.length;
            if (oldLen == newLen)
            {
                _buffer[pos .. pos + newLen] = newValue[];
            }
            else
            {
                size_t diff = newLen - oldLen;
                if (diff > 0)
                {
                    ensureCapacity(_length + diff);
                    shiftRight(pos + oldLen, diff);
                    _buffer[pos .. pos + newLen] = newValue[];
                }
                else
                {
                    _buffer[pos .. pos + newLen] = newValue[];
                    shiftLeft(pos + newLen, -diff);
                }
            }
            pos += newLen;
        }
        return this;
    }

    // Overloads for replace with startIndex, count

    StringBuilder replace(char oldChar, char newChar, size_t startIndex, size_t count)
    {
        size_t end = startIndex + count;
        if (end > _length)
            end = _length;
        for (size_t i = startIndex; i < end; ++i)
        {
            if (_buffer[i] == oldChar)
                _buffer[i] = newChar;
        }
        return this;
    }

    StringBuilder replace(string oldValue, string newValue, size_t startIndex, size_t count)
    {
        size_t end = startIndex + count;
        if (end > _length) end = _length;
        size_t pos = startIndex;
        while ((pos = find(_buffer[0 .. _length], oldValue, pos)) != size_t.max && pos < end)
        {
            size_t oldLen = oldValue.length;
            size_t newLen = newValue.length;
            if (oldLen == newLen)
            {
                _buffer[pos .. pos + newLen] = newValue[];
            }
            else
            {
                size_t diff = newLen - oldLen;
                if (diff > 0)
                {
                    ensureCapacity(_length + diff);
                    shiftRight(pos + oldLen, diff);
                    _buffer[pos .. pos + newLen] = newValue[];
                }
                else
                {
                    _buffer[pos .. pos + newLen] = newValue[];
                    shiftLeft(pos + newLen, -diff);
                }
            }
            pos += newLen;
        }
        return this;
    }

    // Clear

    StringBuilder clear()
    {
        _length = 0;
        return this;
    }

    // CopyTo

    void copyTo(size_t sourceIndex, char[] destination, size_t destinationIndex, size_t count)
    {
        if (sourceIndex + count > _length || destinationIndex + count > destination.length)
            throw new Exception("Invalid range");
        destination[destinationIndex .. destinationIndex + count] = _buffer[sourceIndex .. sourceIndex + count];
    }

    // EnsureCapacity

    size_t ensureCapacity(size_t capacity)
    {
        if (capacity > _buffer.length)
        {
            size_t newCap = _buffer.length * 2;
            if (newCap < capacity)
                newCap = capacity;
            if (newCap > _maxCapacity)
                newCap = _maxCapacity;
            if (newCap > _buffer.length)
                _buffer.length = newCap;
        }
        return _buffer.length;
    }

    // ToString

    override string toString() const
    {
        return _buffer[0 .. _length].idup;
    }

    string toString(size_t startIndex, size_t length) const
    {
        if (startIndex + length > _length)
            throw new Exception("Invalid range");
        return _buffer[startIndex .. startIndex + length].idup;
    }

    // Helper functions

    private void shiftRight(size_t start, size_t count) @trusted
    {
        for (size_t i = _length; i > start; --i)
        {
            _buffer[i + count - 1] = _buffer[i - 1];
        }
        _length += count;
    }

    private void shiftLeft(size_t start, size_t count) @trusted
    {
        for (size_t i = start; i < _length; ++i)
        {
            _buffer[i - count] = _buffer[i];
        }
        _length -= count;
    }

    private size_t find(const(char)[] haystack, string needle, size_t start) @trusted
    {
        if (needle.length > haystack.length || start > haystack.length)
            return size_t.max;
        for (size_t i = start; i + needle.length <= haystack.length; ++i)
        {
            if (haystack[i .. i + needle.length] == needle)
                return i;
        }
        return size_t.max;
    }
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