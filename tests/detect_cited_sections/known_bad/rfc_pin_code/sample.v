s := 'a " b' + 'RFC 9846 section 6.2 says error alerts are fatal'
t := '“one two three four”'
u := 'RFC 9846 section 6.2 says error alerts are fatal “one two three four”'
v := 'RFC 9846 section 6.2 says error alerts are fatal "ab"' // nothing here
w := '"ab"' + '" and more'
x := 1 // ok
y := 'RFC 9846 section 6.2 says error alerts are fatal: "one two three four"'
