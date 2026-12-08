use nqp;

my constant $nibble2pos = nqp::list(
  nqp::list_i(),          #  0
  nqp::list_i(0),         #  1
  nqp::list_i(1),         #  2
  nqp::list_i(0,1),       #  3
  nqp::list_i(2),         #  4
  nqp::list_i(0,2),       #  5
  nqp::list_i(1,2),       #  6
  nqp::list_i(0,1,2),     #  7
  nqp::list_i(3),         #  8
  nqp::list_i(0,3),       #  9
  nqp::list_i(1,3),       # 10
  nqp::list_i(0,1,3),     # 11
  nqp::list_i(2,3),       # 12
  nqp::list_i(0,2,3),     # 13
  nqp::list_i(1,2,3),     # 14
  nqp::list_i(0,1,2,3)    # 15
);

my class IterateBits does Iterator {
    has Int $!bitmap;   # the bitmap we're looking at
    has int $!offset;   # the current offset towards nibbles
    has     $!list;     # list of positions for current nibble

    method !SET-SELF(\bitmap) {
        $!bitmap := nqp::islt_I(nqp::decont(bitmap),0)
          ?? bitswap(bitmap)
          !! nqp::decont(bitmap);
        $!offset = -4;  # UNCOVERABLE
        $!list  := nqp::atpos($nibble2pos,0);  # UNCOVERABLE
        self
    }
    method new(\bitmap) { nqp::create(self)!SET-SELF(bitmap) }

    method pull-one() {
        nqp::if(
          nqp::elems($!list),
          nqp::add_i($!offset,nqp::shift_i($!list)),   # value ready
          nqp::if(                                     # value NOT ready
            $!bitmap,
            nqp::stmts(                                 # not done yet
              nqp::while(
                $!bitmap && nqp::isfalse(
                  my int $index = nqp::bitand_I($!bitmap,15,Int)
                ),
                nqp::stmts(                              # next nibble
                  ($!offset  = $!offset + 4),
                  ($!bitmap := nqp::bitshiftr_I($!bitmap,4,Int))
                )
              ),
              nqp::if(                                  # done searching
                $!bitmap,
                nqp::stmts(                              # found nibble
                  (my int $pos = nqp::add_i(              # convert index
                    ($!offset = nqp::add_i($!offset,4)),  # to position by
                    nqp::shift_i(                         # fetching value
                      ($!list := nqp::clone(              # from the right
                        nqp::atpos($nibble2pos,$index)    # list
                      ))
                    )
                  )),
                  ($!bitmap := nqp::bitshiftr_I($!bitmap,4,Int)),
                  $pos
                ),
                IterationEnd                              # done now
              )
            ),
            IterationEnd                                 # already done
          )
        )
    }
}

sub bitswap(Int:D \bitmap --> Int:D) is export {
    nqp::neg_I(nqp::add_I(nqp::decont(bitmap),1,Int),Int)
}

sub bit(Int:D \bitmap, UInt:D \offset --> Bool:D) is export {
    nqp::hllbool(
      nqp::bitand_I(
        nqp::if(
          nqp::islt_I(nqp::decont(bitmap),0),
          bitswap(bitmap),
          nqp::decont(bitmap)
        ),
        nqp::bitshiftl_I(1,offset,Int),
        Int
      )
    )
}

sub bits(Int:D \bitmap --> Seq:D) is export {
    Seq.new: IterateBits.new(bitmap)
}

proto sub bitcnt(|) is export {*}
multi sub bitcnt(uint64 $x is copy) {
    $x = nqp::sub_i(
           $x,
           nqp::bitand_i(
             nqp::bitshiftr_i($x,1),
             0x5555_5555_5555_5555
           )
         );

    $x = nqp::add_i(  # UNCOVERABLE
           nqp::bitand_i($x,0x3333_3333_3333_3333),
           nqp::bitand_i(
             nqp::bitshiftr_i($x,2),
             0x3333_3333_3333_3333
           )
         );

    $x = nqp::bitand_i(  # UNCOVERABLE
           nqp::add_i($x,nqp::bitshiftr_i($x,4)),
           0x0F0F_0F0F_0F0F_0F0F
         );

    nqp::bitshiftr_i(
      nqp::mul_i($x,0x0101_0101_0101_0101),
      56
    )
}

multi sub bitcnt(Int:D \bitmap --> Int:D) is export {
    my $bitmap := nqp::decont(bitmap);
    my uint $ubitmap;
    my uint $bits;

    nqp::if(
      $bitmap && nqp::isne_I($bitmap,-1),
      nqp::stmts(                                 # has significant bits
        nqp::if(
          nqp::isle_I($bitmap,0),
          $bitmap := bitswap($bitmap)
        ),
        nqp::if(
          nqp::isbig_I($bitmap),
          nqp::stmts(                             # big integer, slow path
            ($bits = bitcnt(
              $ubitmap = nqp::bitand_I($bitmap,0xFFFF_FFFF_FFFF_FFFF,Int)
            )),
            nqp::while(
              ($bitmap := nqp::bitshiftr_I($bitmap,64,Int)),
              $bits = nqp::add_i(
                $bits,
                bitcnt(
                  $ubitmap = nqp::bitand_I($bitmap,0xFFFF_FFFF_FFFF_FFFF,Int)
                )
              )
            ),
            $bits
          ),
          bitcnt($ubitmap = $bitmap),             # can use native logic
        )
      ),
      0                                           # no significant bits
    )
}

# vim: expandtab shiftwidth=4
