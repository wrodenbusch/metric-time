// C++ iostreams format time through glibc's internal __strftime_l.
#include <ctime>
#include <iomanip>
#include <iostream>
int main(int, char **argv)
{
    std::time_t t = std::atoll(argv[1]);
    std::tm tm = *std::localtime(&t);
    std::cout << std::put_time(&tm, "%Y-%m-%d %H:%M:%S") << "\n";
    return 0;
}
