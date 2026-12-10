def wrap32(a):  return ((a + 2**31) % 2**32) - 2**31
def sat16(a):   return max(-32768, min(32767, a))

def fir(x, h):
    y = []
    for n in range(len(x)):
        acc = 0
        for k in range(16):
            if n - k >= 0:
                acc += h[k] * x[n - k]
        acc = wrap32(acc)
        acc = wrap32(acc + 0x4000)
        y.append(sat16(acc >> 15))
    return y