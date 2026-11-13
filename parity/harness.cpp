// Gabarito de paridade: roda o tokenizador e o ReadingLoop do RSVP Nano sobre corpus.txt
// e imprime as respostas que o porte em Lua precisa reproduzir.
//   T <idx> <palavra>                     tokens do RsvpTokenizer
//   D <wpm,long,complex,punct> <idx> <ms> currentWordDurationMs
//   S <idx> <0|1>                         currentWordEndsSentence
//   W <wpm_ini> <delta> <wpm_fim>         adjustWpm, 5 passos por sequência
#include <cstdio>
#include <fstream>
#include <iterator>
#include <string>
#include <vector>

#include "reader/ReadingLoop.h"
#include "text/RsvpTokenizer.h"

int main(int argc, char** argv) {
    const char* path = argc > 1 ? argv[1] : "corpus.txt";
    std::ifstream in(path, std::ios::binary);
    std::string text((std::istreambuf_iterator<char>(in)), std::istreambuf_iterator<char>());
    if (text.empty()) {
        std::fprintf(stderr, "corpus vazio: %s\n", path);
        return 1;
    }

    std::vector<std::string> words;
    size_t count = 0;
    size_t lineStart = 0;
    while (lineStart <= text.size()) {
        size_t lineEnd = text.find('\n', lineStart);
        if (lineEnd == std::string::npos)
            lineEnd = text.size();
        RsvpText::appendLineWords(
            std::string_view(text).substr(lineStart, lineEnd - lineStart),
            [&](const std::string& token) {
                words.push_back(token);
                ++count;
                return true;
            },
            count, nullptr);
        lineStart = lineEnd + 1;
    }

    for (size_t i = 0; i < words.size(); ++i)
        std::printf("T\t%zu\t%s\n", i, words[i].c_str());

    const int cfgs[][4] = {
        {100, 200, 200, 200}, {300, 200, 200, 200}, {600, 200, 200, 200}, {300, 0, 0, 0}, {450, 600, 50, 350},
    };
    ReadingSession r;
    ReadingLoop::setWords(r, words, 0);
    for (const auto& c : cfgs) {
        settings::ReadingSettings s{};
        s.wpm = static_cast<uint16_t>(c[0]);
        s.pacing.longWordDelayMs = static_cast<uint16_t>(c[1]);
        s.pacing.complexWordDelayMs = static_cast<uint16_t>(c[2]);
        s.pacing.punctuationDelayMs = static_cast<uint16_t>(c[3]);
        for (size_t i = 0; i < words.size(); ++i) {
            ReadingLoop::seekTo(r, i);
            std::printf("D\t%d,%d,%d,%d\t%zu\t%u\n", c[0], c[1], c[2], c[3], i,
                        static_cast<unsigned>(ReadingLoop::currentWordDurationMs(r, s)));
        }
    }

    for (size_t i = 0; i < words.size(); ++i) {
        ReadingLoop::seekTo(r, i);
        std::printf("S\t%zu\t%d\n", i, ReadingLoop::currentWordEndsSentence(r) ? 1 : 0);
    }

    const int starts[] = {10, 90, 95, 100, 105, 290, 1000};
    for (int start : starts) {
        for (int delta : {1, -1}) {
            settings::ReadingSettings s{};
            s.wpm = static_cast<uint16_t>(start);
            for (int step = 0; step < 5; ++step) {
                const int before = s.wpm;
                ReadingLoop::adjustWpm(s, delta);
                std::printf("W\t%d\t%d\t%d\n", before, delta, static_cast<int>(s.wpm));
            }
        }
    }
    return 0;
}
