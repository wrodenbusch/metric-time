// A minimal JSON reader for the test suite only: enough to load vectors/vectors.json.
// Numbers are kept as their source text (the vectors hold integers only); strings are
// decoded to UTF-8 including \uXXXX escapes and surrogate pairs.
#ifndef EMT_TESTS_JSON_MIN_HPP
#define EMT_TESTS_JSON_MIN_HPP

#include <cstdint>
#include <cstdlib>
#include <map>
#include <memory>
#include <stdexcept>
#include <string>
#include <string_view>
#include <vector>

namespace json_min {

struct value {
    enum class kind { null, boolean, number, string, array, object };
    kind type = kind::null;
    bool boolean = false;
    std::string text;  // number source text, or decoded string
    std::vector<value> items;
    std::map<std::string, value> members;

    const value& operator[](const std::string& key) const {
        const auto it = members.find(key);
        if (type != kind::object || it == members.end()) throw std::runtime_error("json: no member " + key);
        return it->second;
    }
    const std::string& str() const {
        if (type != kind::string) throw std::runtime_error("json: not a string");
        return text;
    }
    std::int64_t integer() const {
        if (type != kind::number) throw std::runtime_error("json: not a number");
        return std::strtoll(text.c_str(), nullptr, 10);
    }
    bool flag() const {
        if (type != kind::boolean) throw std::runtime_error("json: not a boolean");
        return boolean;
    }
    const std::vector<value>& array() const {
        if (type != kind::array) throw std::runtime_error("json: not an array");
        return items;
    }
};

class parser {
public:
    explicit parser(std::string_view s) : s_(s) {}

    value document() {
        value v = any();
        space();
        if (pos_ != s_.size()) fail("trailing data");
        return v;
    }

private:
    [[noreturn]] void fail(const char* what) const {
        throw std::runtime_error(std::string("json: ") + what + " at offset " + std::to_string(pos_));
    }
    void space() {
        while (pos_ < s_.size() && (s_[pos_] == ' ' || s_[pos_] == '\n' || s_[pos_] == '\t' || s_[pos_] == '\r')) ++pos_;
    }
    char peek() {
        if (pos_ >= s_.size()) fail("unexpected end");
        return s_[pos_];
    }
    void expect(char c) {
        if (peek() != c) fail("unexpected character");
        ++pos_;
    }
    bool literal(std::string_view word) {
        if (s_.substr(pos_, word.size()) != word) return false;
        pos_ += word.size();
        return true;
    }
    unsigned hex4() {
        unsigned v = 0;
        for (int k = 0; k < 4; ++k) {
            const char c = peek();
            ++pos_;
            v <<= 4;
            if (c >= '0' && c <= '9') v |= static_cast<unsigned>(c - '0');
            else if (c >= 'a' && c <= 'f') v |= static_cast<unsigned>(c - 'a' + 10);
            else if (c >= 'A' && c <= 'F') v |= static_cast<unsigned>(c - 'A' + 10);
            else fail("bad \\u escape");
        }
        return v;
    }
    static void utf8(std::string& out, unsigned cp) {
        if (cp < 0x80) {
            out.push_back(static_cast<char>(cp));
        } else if (cp < 0x800) {
            out.push_back(static_cast<char>(0xC0 | (cp >> 6)));
            out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
        } else if (cp < 0x10000) {
            out.push_back(static_cast<char>(0xE0 | (cp >> 12)));
            out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
            out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
        } else {
            out.push_back(static_cast<char>(0xF0 | (cp >> 18)));
            out.push_back(static_cast<char>(0x80 | ((cp >> 12) & 0x3F)));
            out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
            out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
        }
    }
    std::string string() {
        expect('"');
        std::string out;
        for (;;) {
            const char c = peek();
            ++pos_;
            if (c == '"') return out;
            if (c != '\\') {
                out.push_back(c);
                continue;
            }
            const char e = peek();
            ++pos_;
            switch (e) {
            case '"': out.push_back('"'); break;
            case '\\': out.push_back('\\'); break;
            case '/': out.push_back('/'); break;
            case 'b': out.push_back('\b'); break;
            case 'f': out.push_back('\f'); break;
            case 'n': out.push_back('\n'); break;
            case 'r': out.push_back('\r'); break;
            case 't': out.push_back('\t'); break;
            case 'u': {
                unsigned cp = hex4();
                if (cp >= 0xD800 && cp < 0xDC00) {  // high surrogate: a low one must follow
                    expect('\\');
                    expect('u');
                    const unsigned lo = hex4();
                    if (lo < 0xDC00 || lo > 0xDFFF) fail("bad surrogate pair");
                    cp = 0x10000 + ((cp - 0xD800) << 10) + (lo - 0xDC00);
                }
                utf8(out, cp);
                break;
            }
            default: fail("bad escape");
            }
        }
    }
    value any() {
        space();
        value v;
        const char c = peek();
        if (c == '{') {
            v.type = value::kind::object;
            ++pos_;
            space();
            if (peek() == '}') {
                ++pos_;
                return v;
            }
            for (;;) {
                space();
                std::string key = string();
                space();
                expect(':');
                v.members.emplace(std::move(key), any());
                space();
                if (peek() == ',') {
                    ++pos_;
                    continue;
                }
                expect('}');
                return v;
            }
        }
        if (c == '[') {
            v.type = value::kind::array;
            ++pos_;
            space();
            if (peek() == ']') {
                ++pos_;
                return v;
            }
            for (;;) {
                v.items.push_back(any());
                space();
                if (peek() == ',') {
                    ++pos_;
                    continue;
                }
                expect(']');
                return v;
            }
        }
        if (c == '"') {
            v.type = value::kind::string;
            v.text = string();
            return v;
        }
        if (literal("true")) {
            v.type = value::kind::boolean;
            v.boolean = true;
            return v;
        }
        if (literal("false")) {
            v.type = value::kind::boolean;
            return v;
        }
        if (literal("null")) return v;
        const std::size_t start = pos_;
        while (pos_ < s_.size() && (s_[pos_] == '-' || s_[pos_] == '+' || s_[pos_] == '.' || s_[pos_] == 'e' ||
                                    s_[pos_] == 'E' || (s_[pos_] >= '0' && s_[pos_] <= '9')))
            ++pos_;
        if (pos_ == start) fail("unexpected character");
        v.type = value::kind::number;
        v.text = std::string(s_.substr(start, pos_ - start));
        return v;
    }

    std::string_view s_;
    std::size_t pos_ = 0;
};

inline value parse(std::string_view text) { return parser(text).document(); }

}  // namespace json_min

#endif  // EMT_TESTS_JSON_MIN_HPP
